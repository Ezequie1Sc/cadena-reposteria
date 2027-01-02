import {
  Map as MapLibre,
  Marker,
  NavigationControl,
  getVersion,
  setWorkerUrl,
  type GeoJSONSourceSpecification,
  type LayerSpecification,
  type StyleSpecification,
} from 'maplibre-gl';
import type { ThemeId } from '../../../../core/theme/theme.service';
import type { Point } from './geocoder';

const STYLE_URL = 'https://tiles.openfreemap.org/styles/positron';
/** Desde este acercamiento se distinguen las calles y un toque identifica un punto útil. */
const STREET_ZOOM = 14;
const mexico = { center: [-101.5, 23.6] as [number, number], zoom: 3.7 };

interface Palette {
  land: string;
  town: string;
  water: string;
  park: string;
  building: string;
  road: string;
  casing: string;
  text: string;
  halo: string;
}
const palettes: Record<ThemeId, Palette> = {
  light: {
    land: '#f6f6f4',
    town: '#efefec',
    water: '#c9d7de',
    park: '#dde8d8',
    building: '#e4e4e0',
    road: '#ffffff',
    casing: '#d0d0d0',
    text: '#333333',
    halo: '#ffffff',
  },
  dark: {
    land: '#1b1b1f',
    town: '#202025',
    water: '#15252f',
    park: '#1d2c22',
    building: '#2a2a30',
    road: '#4a4a52',
    casing: '#35353c',
    text: '#dedee3',
    halo: '#18181b',
  },
  cocoa: {
    land: '#f8efe1',
    town: '#f2e5d3',
    water: '#bfd2d1',
    park: '#dbe0bf',
    building: '#e8d6c0',
    road: '#fffdf8',
    casing: '#d3bba0',
    text: '#4b3325',
    halo: '#fffaf1',
  },
  burgundy: {
    land: '#fbf6f6',
    town: '#f6ecec',
    water: '#c8d8df',
    park: '#dfe9d8',
    building: '#eddddf',
    road: '#ffffff',
    casing: '#dcc3c6',
    text: '#3b2529',
    halo: '#ffffff',
  },
};

export interface BranchMapEvents {
  ready(): void;
  failed(): void;
  incomplete(): void;
  placed(point: Point): void;
  /** El mapa estaba demasiado alejado para elegir un punto. */
  closer(): void;
}

let stylesheet: Promise<void> | undefined;
function loadStylesheet() {
  return (stylesheet ??= new Promise<void>((resolve, reject) => {
    const link = document.createElement('link');
    link.rel = 'stylesheet';
    link.href = new URL('maplibre/maplibre-gl.css?v=' + getVersion(), document.baseURI).href;
    link.onload = () => resolve();
    link.onerror = () => {
      link.remove();
      stylesheet = undefined;
      reject(new Error('stylesheet'));
    };
    document.head.append(link);
  }));
}

export class BranchMap {
  private readonly map: MapLibre;
  private marker?: Marker;
  private device?: { point: Point; accuracy: number };
  private locked = false;
  private ready = false;

  static async create(
    container: HTMLElement,
    theme: ThemeId,
    start: Point | null,
    events: BranchMapEvents,
    signal: AbortSignal,
  ) {
    const [style] = await Promise.all([
      fetch(STYLE_URL, { signal }).then((response) => {
        if (!response.ok) throw new Error('style');
        return response.json() as Promise<StyleSpecification>;
      }),
      loadStylesheet(),
    ]);
    signal.throwIfAborted();
    return new BranchMap(container, style, theme, start, events);
  }

  private constructor(
    container: HTMLElement,
    private readonly base: StyleSpecification,
    private theme: ThemeId,
    start: Point | null,
    private readonly events: BranchMapEvents,
  ) {
    setWorkerUrl(
      new URL('maplibre/maplibre-gl-worker.mjs?v=' + getVersion(), document.baseURI).href,
    );
    this.map = new MapLibre({
      container,
      style: this.style(),
      ...(start ? { center: [start.lng, start.lat] as [number, number], zoom: 16 } : mexico),
      maxZoom: 19,
      minZoom: 2,
      dragRotate: false,
      pitchWithRotate: false,
      touchPitch: false,
      // En pantallas táctiles un dedo desplaza el formulario y dos mueven el mapa.
      cooperativeGestures: matchMedia('(pointer: coarse)').matches,
      locale: {
        'Map.Title': 'Mapa de la sucursal',
        'Marker.Title': 'Marcador de la sucursal',
        'NavigationControl.ZoomIn': 'Acercar',
        'NavigationControl.ZoomOut': 'Alejar',
        'AttributionControl.ToggleAttribution': 'Mostrar créditos del mapa',
        'CooperativeGesturesHandler.WindowsHelpText': 'Usa Ctrl y la rueda para acercar el mapa',
        'CooperativeGesturesHandler.MacHelpText': 'Usa ⌘ y la rueda para acercar el mapa',
        'CooperativeGesturesHandler.MobileHelpText': 'Usa dos dedos para mover el mapa',
      },
    });
    this.map.touchZoomRotate.disableRotation();
    this.map.keyboard.disableRotation();
    this.map.addControl(new NavigationControl({ showCompass: false }), 'bottom-right');
    this.map.once('load', () => {
      this.ready = true;
      events.ready();
    });
    this.map.on('error', (event) => {
      // Un azulejo perdido deja un hueco. Sin estilo ni fuente no hay mapa.
      if (this.ready || 'tile' in event) events.incomplete();
      else events.failed();
    });
    this.map.on('click', (event) => {
      if (this.marker?.getElement().contains(event.originalEvent.target as Node)) return;
      this.choose(event.lngLat.wrap());
    });
  }

  placeAtCenter() {
    this.choose(this.map.getCenter().wrap());
  }
  get center(): Point {
    const { lat, lng } = this.map.getCenter().wrap();
    return { lat, lng };
  }

  private choose(point: Point) {
    if (this.locked) return;
    if (this.map.getZoom() < STREET_ZOOM) {
      this.map.flyTo({
        center: [point.lng, point.lat],
        zoom: Math.min(this.map.getZoom() + 4, STREET_ZOOM + 1),
      });
      this.events.closer();
    } else this.events.placed({ lat: point.lat, lng: point.lng });
  }

  setMarker(point: Point | null) {
    if (!point) {
      this.marker?.remove();
      this.marker = undefined;
      return;
    }
    if (!this.marker) {
      this.marker = this.createMarker().setLngLat([point.lng, point.lat]).addTo(this.map);
      const element = this.marker.getElement();
      element.setAttribute('role', 'button');
      element.setAttribute(
        'aria-label',
        'Marcador de la sucursal. Usa las flechas para ajustar su posición.',
      );
      element.tabIndex = 0;
    } else this.marker.setLngLat([point.lng, point.lat]);
    this.marker.setDraggable(!this.locked);
  }

  focusMarker() {
    this.marker?.getElement().focus({ preventScroll: true });
  }

  private createMarker() {
    const element = document.createElement('div');
    element.className = 'branch-pin';
    element.innerHTML =
      '<svg viewBox="0 0 40 50" width="40" height="50" aria-hidden="true"><path d="M20 2C10 2 3 9.3 3 19c0 12 17 29 17 29s17-17 17-29C37 9.3 30 2 20 2z"/><circle cx="20" cy="19" r="6.5"/></svg>';
    const marker = new Marker({ element, anchor: 'bottom', draggable: true });
    const moved = () => {
      const { lat, lng } = marker.getLngLat().wrap();
      this.events.placed({ lat, lng });
    };
    marker.on('dragend', moved);
    element.addEventListener('keydown', (event) => {
      const step = event.shiftKey ? 40 : 6;
      const shift = {
        ArrowUp: [0, -step],
        ArrowDown: [0, step],
        ArrowLeft: [-step, 0],
        ArrowRight: [step, 0],
      }[event.key];
      if (!shift || this.locked) return;
      event.preventDefault();
      event.stopPropagation();
      const pixel = this.map.project(marker.getLngLat());
      marker.setLngLat(this.map.unproject([pixel.x + shift[0], pixel.y + shift[1]]));
      moved();
    });
    return marker;
  }

  setDevice(point: Point | null, accuracy = 0) {
    this.device = point ? { point, accuracy } : undefined;
    this.map.setStyle(this.style());
    if (!point) return;
    // El círculo de precisión debe caber en el mapa.
    const span = Math.max(accuracy, 40) * 2.6;
    const pixels = Math.min(this.map.getContainer().clientHeight, 360);
    const zoom = Math.log2((156543 * Math.cos((point.lat * Math.PI) / 180) * pixels) / span) - 1;
    this.fly(point, Math.min(17, zoom));
  }

  setTheme(theme: ThemeId) {
    if (theme === this.theme) return;
    this.theme = theme;
    this.map.setStyle(this.style());
  }
  setLocked(locked: boolean) {
    this.locked = locked;
    this.marker?.setDraggable(!locked);
  }
  fly(point: Point, zoom = Math.max(this.map.getZoom(), 16)) {
    this.map.flyTo({ center: [point.lng, point.lat], zoom, duration: 1100 });
  }
  destroy() {
    this.marker?.remove();
    this.map.remove();
  }

  private style(): StyleSpecification {
    const colors = palettes[this.theme];
    const style = structuredClone(this.base);
    // Los escudos de carretera no ayudan a ubicar un local y solo tienen versión clara.
    style.layers = style.layers
      .filter((layer) => !/shield/.test(layer.id))
      .map((layer) => paint(layer, colors));
    if (this.device) {
      style.sources['device'] = { type: 'geojson', data: circle(this.device) };
      const blue = this.theme === 'dark' ? '#60a5fa' : '#1d4ed8';
      style.layers.push(
        {
          id: 'device-accuracy',
          type: 'fill',
          source: 'device',
          filter: ['==', ['geometry-type'], 'Polygon'],
          paint: { 'fill-color': blue, 'fill-opacity': 0.14, 'fill-outline-color': blue },
        },
        {
          id: 'device-point',
          type: 'circle',
          source: 'device',
          filter: ['==', ['geometry-type'], 'Point'],
          paint: {
            'circle-radius': 7,
            'circle-color': blue,
            'circle-stroke-color': '#ffffff',
            'circle-stroke-width': 2.5,
          },
        },
      );
    }
    return style;
  }
}

function paint(layer: LayerSpecification, c: Palette): LayerSpecification {
  const { id } = layer;
  if (layer.type === 'background') return { ...layer, paint: { 'background-color': c.land } };
  if (layer.type === 'fill') {
    const color = /water/.test(id)
      ? c.water
      : /park|wood/.test(id)
        ? c.park
        : /residential/.test(id)
          ? c.town
          : /building/.test(id)
            ? c.building
            : c.land;
    const outline = /building/.test(id) ? { 'fill-outline-color': c.casing } : {};
    return { ...layer, paint: { ...layer.paint, 'fill-color': color, ...outline } };
  }
  if (layer.type === 'line') {
    const color = /waterway/.test(id)
      ? c.water
      : /inner/.test(id)
        ? c.road
        : /dashline|pier/.test(id)
          ? c.land
          : c.casing;
    return { ...layer, paint: { ...layer.paint, 'line-color': color } };
  }
  if (layer.type === 'symbol') {
    return {
      ...layer,
      layout: {
        ...layer.layout,
        'text-field': ['coalesce', ['get', 'name:es'], ['get', 'name']],
      },
      paint: { ...layer.paint, 'text-color': c.text, 'text-halo-color': c.halo },
    };
  }
  return layer;
}

function circle({
  point,
  accuracy,
}: {
  point: Point;
  accuracy: number;
}): GeoJSONSourceSpecification['data'] {
  const border = Array.from({ length: 65 }, (_, i) => {
    const angle = ((i % 64) / 32) * Math.PI;
    const lat = (accuracy * Math.sin(angle)) / 111195;
    const lng =
      (accuracy * Math.cos(angle)) / (111195 * Math.cos((point.lat * Math.PI) / 180) || 1);
    return [point.lng + lng, point.lat + lat];
  });
  return {
    type: 'FeatureCollection',
    features: [
      { type: 'Feature', properties: {}, geometry: { type: 'Polygon', coordinates: [border] } },
      {
        type: 'Feature',
        properties: {},
        geometry: { type: 'Point', coordinates: [point.lng, point.lat] },
      },
    ],
  };
}
