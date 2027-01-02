import { inject, Injectable } from '@angular/core';
import { HttpErrorResponse } from '@angular/common/http';
import { firstValueFrom, fromEvent, takeUntil, timeout } from 'rxjs';
import { Api, Query } from '../../../../core/http/api';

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
  review: boolean;
}
export class GeocodingError extends Error {
  constructor(readonly kind: 'offline' | 'limit' | 'provider') {
    super(kind);
  }
}

export function metersBetween(a: Point, b: Point) {
  const rad = Math.PI / 180;
  const x = (b.lng - a.lng) * rad * Math.cos(((a.lat + b.lat) / 2) * rad);
  const y = (b.lat - a.lat) * rad;
  return Math.hypot(x, y) * 6371008;
}

interface Result {
  lat: number;
  lon: number;
  tipo: string;
  revisar_direccion: boolean;
  nombre: string | null;
  calle: string | null;
  numero_exterior: string | null;
  colonia: string | null;
  localidad: string | null;
  municipio: string | null;
  estado: string | null;
  codigo_postal: string | null;
}

@Injectable({ providedIn: 'root' })
export class Geocoder {
  private readonly api = inject(Api);

  async search(q: string, signal: AbortSignal) {
    const places = await this.request('autocomplete', { q }, signal);
    const seen = new Set<string>();
    return places.filter(({ lat, lng, title, detail }) => {
      const id = [lat, lng, title, detail].join('|');
      return !seen.has(id) && seen.add(id);
    });
  }

  async reverse(point: Point, signal: AbortSignal): Promise<Place | null> {
    const [place] = await this.request('reverse', {
      lat: point.lat.toFixed(5),
      lon: point.lng.toFixed(5),
    }, signal);
    if (!place) return null;
    const distance = metersBetween(point, place);
    if (distance > 5000) return null;
    if (distance > 30 && place.precision === 'exact') place.address.direccion = place.road;
    if (distance > 400) place.address.direccion = '';
    return place;
  }

  private async request(path: string, query: Query, signal: AbortSignal) {
    signal.throwIfAborted();
    try {
      const rows = await firstValueFrom(
        this.api.read$<Result[]>('/geocoding/' + path, query).pipe(
          takeUntil(fromEvent(signal, 'abort')), timeout(10000),
        ),
      );
      return rows.map(toPlace).filter((place) => !!place.title);
    } catch (error) {
      if (signal.aborted) throw error;
      if (error instanceof HttpErrorResponse && error.status === 429)
        throw new GeocodingError('limit');
      throw new GeocodingError(navigator.onLine ? 'provider' : 'offline');
    }
  }
}

function toPlace(row: Result): Place {
  const { calle, numero_exterior, colonia, localidad, municipio, estado, codigo_postal, tipo } = row;
  const city = localidad || municipio || '';
  // Las sucursales tienen una sola ciudad. Conservamos el municipio distinto en la dirección.
  const extra = [colonia, municipio].filter((v) => v && v !== city);
  const withArea = (road: string | null) => [...new Set([road, ...extra].filter(Boolean))].join(', ');
  const line = [calle, numero_exterior].filter(Boolean).join(' ');
  const business = ['house', 'building', 'amenity', 'other'].includes(tipo);
  const title = (numero_exterior && line) || row.nombre || line || colonia || city || estado || codigo_postal || '';
  const around = [line, colonia, city, municipio, estado, codigo_postal];
  return {
    review: row.revisar_direccion,
    lat: row.lat,
    lng: row.lon,
    title,
    detail: [...new Set(around)].filter((v) => v && v !== title).join(', '),
    precision: numero_exterior || (business && (calle || row.nombre)) ? 'exact' : calle ? 'street' : 'area',
    wide: ['city', 'county', 'state', 'country', 'postcode'].includes(tipo),
    address: {
      direccion: withArea(line),
      ciudad: city,
      estado: estado || '',
      codigo_postal: codigo_postal || '',
    },
    road: withArea(calle),
  };
}
