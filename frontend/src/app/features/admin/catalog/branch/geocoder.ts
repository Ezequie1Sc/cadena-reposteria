export const addressKeys = ['direccion', 'ciudad', 'estado', 'codigo_postal'] as const;
export type AddressKey = (typeof addressKeys)[number];
export type Address = Record<AddressKey, string>;
export interface Point {
  lat: number;
  lng: number;
}
export interface Place extends Point {
  title: string;
  detail: string;
  /** exact: número o establecimiento. street: punto de la calle. area: ciudad, colonia o estado. */
  precision: 'exact' | 'street' | 'area';
  /** Ciudad, municipio o estado: su centro no sirve ni como punto de partida. */
  wide: boolean;
  address: Address;
  /** Calle y colonia, sin número. */
  road: string;
}
export class GeocodingError extends Error {
  constructor(readonly kind: 'offline' | 'limit' | 'provider') {
    super(kind);
  }
}

interface Feature {
  properties?: Record<string, unknown>;
  geometry?: { coordinates?: unknown };
}
interface Settings {
  provider: 'photon' | 'geoapify';
  url: string;
  key: string;
}
const defaults: Record<string, string> = { geoapify: 'https://api.geoapify.com/v1/geocode/' };

export function metersBetween(a: Point, b: Point) {
  const rad = Math.PI / 180;
  const x = (b.lng - a.lng) * rad * Math.cos(((a.lat + b.lat) / 2) * rad);
  const y = (b.lat - a.lat) * rad;
  return Math.hypot(x, y) * 6371008;
}

/** Se comparte entre formularios: reabrir no repite consultas. */
const cache = new Map<string, Place[]>();

/**
 * Photon y Geoapify responden con GeoJSON y los mismos nombres de propiedades. El proveedor se elige
 * en config.json ("geocoding"), así puede cambiarse sin publicar una versión nueva.
 */
export class Geocoder {
  private constructor(private readonly settings: Settings) {}

  static async load(signal: AbortSignal): Promise<Geocoder | null> {
    const response = await fetch(new URL('config.json', document.baseURI), { signal });
    const value = response.ok ? (await response.json())?.geocoding : null;
    const provider = value?.provider;
    if (provider !== 'photon' && provider !== 'geoapify') return null;
    const key = typeof value.key === 'string' ? value.key : '';
    if (provider === 'geoapify' && !key) return null;
    try {
      const url = new URL(value.url ?? defaults[provider]);
      if (url.protocol !== 'https:') return null;
      return new Geocoder({ provider, key, url: url.href.replace(/\/*$/, '/') });
    } catch {
      return null;
    }
  }

  /**
   * Photon es un servidor público para consultas ocasionales y bloquea a quien lo usa de más. Con él
   * se busca solo al pedirlo. Geoapify admite sugerencias mientras se escribe.
   */
  get typeahead() {
    return this.settings.provider === 'geoapify';
  }

  get credit() {
    return this.settings.provider === 'geoapify'
      ? { name: 'Geoapify', url: 'https://www.geoapify.com/' }
      : { name: 'Photon', url: 'https://photon.komoot.io/' };
  }

  /** Busca en todo el país. No depende de dónde esté la persona ni de qué muestre el mapa. */
  async search(text: string, signal: AbortSignal) {
    const geoapify = this.settings.provider === 'geoapify';
    const places = await this.request(
      geoapify ? 'autocomplete' : 'api/',
      geoapify
        ? { text, limit: '6', lang: 'es', filter: 'countrycode:mx' }
        : { q: text, limit: '6', bbox: '-118.5,14.3,-86.6,32.8' },
      signal,
    );
    // Un mismo edificio puede venir varias veces con idéntico texto.
    const seen = new Set<string>();
    return places.filter(({ title, detail }) => {
      const text = title + '|' + detail;
      return !seen.has(text) && seen.add(text);
    });
  }

  async reverse(point: Point, signal: AbortSignal): Promise<Address | null> {
    const query: Record<string, string> = {
      // Un metro de precisión: suficiente para la dirección y permite reutilizar la respuesta.
      lat: point.lat.toFixed(5),
      lon: point.lng.toFixed(5),
    };
    if (this.settings.provider === 'geoapify') query['lang'] = 'es';
    const [place] = await this.request('reverse', query, signal);
    if (!place) return null;
    const distance = metersBetween(point, place);
    // Un número vecino no es el número de la sucursal.
    if (distance > 30 && place.precision === 'exact') place.address.direccion = place.road;
    if (distance > 400) place.address.direccion = '';
    return distance > 5000 ? null : place.address;
  }

  private async request(path: string, query: Record<string, string>, signal: AbortSignal) {
    const url = new URL(path, this.settings.url);
    for (const [name, value] of Object.entries(query)) url.searchParams.set(name, value);
    const id = url.href;
    const known = cache.get(id);
    if (known) return structuredClone(known);
    if (this.settings.key) url.searchParams.set('apiKey', this.settings.key);
    let response: Response;
    try {
      response = await fetch(url, {
        signal: AbortSignal.any([signal, AbortSignal.timeout(10000)]),
        credentials: 'omit',
      });
    } catch (error) {
      if (signal.aborted) throw error;
      throw new GeocodingError(navigator.onLine ? 'provider' : 'offline');
    }
    if (!response.ok) throw new GeocodingError(response.status === 429 ? 'limit' : 'provider');
    const body = await response.json().catch(() => null);
    if (!Array.isArray(body?.features)) throw new GeocodingError('provider');
    const places = body.features.flatMap((item: Feature) => toPlace(item) ?? []) as Place[];
    cache.set(id, places);
    return structuredClone(places);
  }
}

function toPlace(feature: Feature): Place | null {
  const p = feature.properties ?? {};
  const coordinates = feature.geometry?.coordinates;
  if (!Array.isArray(coordinates)) return null;
  const [lng, lat] = coordinates.map(Number);
  if (!(Math.abs(lat) <= 90 && Math.abs(lng) <= 180)) return null;
  const text = (key: string) => (typeof p[key] === 'string' ? (p[key] as string).trim() : '');
  const kind = text('result_type') || text('type');
  const name = text('name');
  const street = text('street') || (kind === 'street' ? name : '');
  const number = street && text('housenumber');
  const line = [street, number].filter(Boolean).join(' ');
  const state = text('state') || (kind === 'state' ? name : '');
  // Los proveedores no siempre informan la localidad. El municipio es el dato oficial más cercano.
  const city =
    text('city') ||
    (kind === 'city' ? name : '') ||
    text('town') ||
    text('village') ||
    text('municipality') ||
    text('county').replace(/^municipio de /i, '') ||
    (state === 'Ciudad de México' ? state : '');
  const area =
    [text('suburb'), text('district'), text('locality')].find((part) => part && part !== city) ??
    '';
  const business =
    kind === 'house' || kind === 'building' || kind === 'amenity' || kind === 'other';
  const precision = number || (business && (street || name)) ? 'exact' : street ? 'street' : 'area';
  const withArea = (road: string) => road && [road, area].filter(Boolean).join(', ');
  const title = (number ? line : '') || name || line || area || city || state;
  if (!title) return null;
  const around = [line !== title ? line : '', area, city, state, text('country')];
  return {
    lat,
    lng,
    title,
    precision,
    wide: ['city', 'county', 'state', 'country', 'postcode'].includes(kind),
    detail: [...new Set(around)].filter((part) => part && part !== title).join(', '),
    address: {
      direccion: withArea(line),
      ciudad: city,
      estado: state,
      codigo_postal: text('postcode'),
    },
    road: withArea(street),
  };
}
