import {
  Map as MapLibre,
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
/** Desde este acercamiento se distinguen las calles y el centro identifica un punto útil. */
const STREET_ZOOM = 15;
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
  moving(): void;
  /** Centro del mapa en reposo, o null si está demasiado alejado para elegir un punto. */
  settled(center: Point | null): void;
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
      ...(start ? { center: [start.lng, start.lat] as [number, number], zoom: 17 } : mexico),
      maxZoom: 19,
      minZoom: 2,
      dragRotate: false,
      pitchWithRotate: false,
      touchPitch: false,
      // El marcador está fijo en el centro: acercar no debe cambiar el punto elegido.
      scrollZoom: { around: 'center' },
      touchZoomRotate: { around: 'center' },
      doubleClickZoom: false,
      locale: {
        'Map.Title': 'Mapa de la sucursal. Usa las flechas para moverlo',
        'NavigationControl.ZoomIn': 'Acercar',
        'NavigationControl.ZoomOut': 'Alejar',
        'AttributionControl.ToggleAttribution': 'Mostrar créditos del mapa',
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
      if (this.locked) return;
      const { lat, lng } = event.lngLat.wrap();
      this.fly({ lat, lng }, Math.max(this.map.getZoom(), STREET_ZOOM + 1));
    });
    this.map.on('movestart', () => events.moving());
    this.map.on('moveend', () => events.settled(this.center));
  }

  get center(): Point | null {
    if (this.map.getZoom() < STREET_ZOOM) return null;
    const { lat, lng } = this.map.getCenter().wrap();
    return { lat, lng };
  }

  setDevice(point: Point | null, accuracy = 0) {
    this.device = point ? { point, accuracy } : undefined;
    this.map.setStyle(this.style());
  }

  setTheme(theme: ThemeId) {
    if (theme === this.theme) return;
    this.theme = theme;
    this.map.setStyle(this.style());
  }
  setLocked(locked: boolean) {
    this.locked = locked;
    const { dragPan, keyboard, scrollZoom, touchZoomRotate } = this.map;
    if (locked)
      for (const gesture of [dragPan, keyboard, scrollZoom, touchZoomRotate]) gesture.disable();
    else {
      dragPan.enable();
      keyboard.enable();
      scrollZoom.enable({ around: 'center' });
      touchZoomRotate.enable({ around: 'center' });
    }
  }
  fly(point: Point, zoom = 17) {
    this.map.flyTo({ center: [point.lng, point.lat], zoom, duration: 1100 });
  }
  /**
   * Calle junto al punto según el propio mapa. Vacío si no hay ninguna cerca o si, como en una
   * esquina, hay dos posibles: no se adivina cuál es.
   */
  streetAt(point: Point) {
    if (!this.map.getSource('openmaptiles')) return '';
    const near = new Map<string, number>();
    const roads = this.map.querySourceFeatures('openmaptiles', {
      sourceLayer: 'transportation_name',
    });
    for (const { geometry, properties } of roads) {
      const name = properties['name:es'] ?? properties['name'];
      const lines =
        geometry.type === 'LineString'
          ? [geometry.coordinates]
          : geometry.type === 'MultiLineString'
            ? geometry.coordinates
            : [];
      if (typeof name !== 'string' || !name) continue;
      for (const line of lines)
        for (let i = 1; i < line.length; i++) {
          const meters = metersToSegment(point, line[i - 1], line[i]);
          if (meters < (near.get(name) ?? 50)) near.set(name, meters);
        }
    }
    const [first, second] = [...near].sort((a, b) => a[1] - b[1]);
    return first && first[1] < 35 && (!second || second[1] - first[1] > 15) ? first[0] : '';
  }
  closer() {
    this.map.flyTo({ zoom: Math.min(17, this.map.getZoom() + 4) });
  }
  destroy() {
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

function metersToSegment(point: Point, from: number[], to: number[]) {
  const east = 111195 * Math.cos((point.lat * Math.PI) / 180);
  const [ax, ay] = [(from[0] - point.lng) * east, (from[1] - point.lat) * 111195];
  const [dx, dy] = [(to[0] - from[0]) * east, (to[1] - from[1]) * 111195];
  const along = Math.max(0, Math.min(1, -(ax * dx + ay * dy) / (dx * dx + dy * dy || 1)));
  return Math.hypot(ax + along * dx, ay + along * dy);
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
