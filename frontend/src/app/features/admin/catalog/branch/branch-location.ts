import {
  Component,
  DestroyRef,
  ElementRef,
  computed,
  effect,
  inject,
  input,
  signal,
  untracked,
  viewChild,
  afterNextRender,
} from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { FormControl, FormRecord, ReactiveFormsModule } from '@angular/forms';
import { ThemeService } from '../../../../core/theme/theme.service';
import { Skeleton } from '../../../../shared/components/feedback/feedback';
import { NavIcon } from '../../../../shared/components/icon/icon';
import { DgButton } from '../../../../shared/ui/button';
import { DgControl, DgField } from '../../../../shared/ui/forms/field';
import type { BranchMap } from './branch-map';
import {
  Address,
  AddressKey,
  Geocoder,
  GeocodingError,
  Place,
  Point,
  addressKeys,
} from './geocoder';
import { cityIcon, locateIcon, pinIcon, postalIcon, stateIcon } from './icons';

const reasons: Record<GeocodingError['kind'], string> = {
  offline: 'Sin conexión a internet.',
  limit: 'El servicio de direcciones recibió demasiadas consultas.',
  provider: 'El servicio de direcciones no respondió.',
};
const reason = (error: unknown) =>
  error instanceof GeocodingError ? reasons[error.kind] : reasons.provider;

const coordinateMessages = (name: string, limit: number) => {
  const range = `La ${name} debe estar entre -${limit} y ${limit}.`;
  return { min: range, max: range, pattern: 'Usa solo números y punto decimal.' };
};

/** Edita las coordenadas y la dirección del formulario. Nunca guarda datos por su cuenta. */
@Component({
  selector: 'dg-branch-location',
  imports: [ReactiveFormsModule, Skeleton, NavIcon, DgButton, DgField, DgControl],
  templateUrl: './branch-location.html',
  styleUrl: './branch-location.css',
})
export class BranchLocation {
  readonly form = input.required<FormRecord<FormControl<string>>>();
  readonly saved = input<Point | null>(null);
  readonly busy = input(false);

  readonly icons = {
    pin: pinIcon,
    locate: locateIcon,
    city: cityIcon,
    state: stateIcon,
    postal: postalIcon,
  };
  readonly latitudeMessages = coordinateMessages('latitud', 90);
  readonly longitudeMessages = coordinateMessages('longitud', 180);
  readonly canvas = viewChild.required<ElementRef<HTMLElement>>('canvas');
  readonly mapState = signal<'loading' | 'ready' | 'error'>('loading');
  readonly incomplete = signal(false);
  readonly point = signal<Point | null>(null);
  readonly source = signal('');
  readonly hint = signal('');
  readonly serverError = signal('');

  readonly credit = signal<{ name: string; url: string } | null>(null);
  readonly query = signal('');
  readonly results = signal<Place[]>([]);
  readonly active = signal(-1);
  readonly searchState = signal<'idle' | 'loading' | 'ready' | 'error'>('idle');
  readonly searchError = signal('');
  readonly listOpen = signal(false);

  readonly locating = signal(false);
  readonly locationError = signal('');
  readonly device = signal<(Point & { accuracy: number }) | null>(null);
  readonly precision = computed(() => {
    const meters = this.device()?.accuracy;
    if (meters === undefined) return '';
    return meters < 1000
      ? '±' + Math.max(1, Math.round(meters)) + ' m'
      : '±' + (meters / 1000).toLocaleString('es-MX', { maximumFractionDigits: 1 }) + ' km';
  });

  readonly lookup = signal<'idle' | 'loading' | 'done' | 'empty' | 'error'>('idle');
  readonly lookupError = signal('');
  readonly suggestion = signal<Address | null>(null);
  readonly suggestionText = computed(() => {
    const value = this.suggestion();
    return value
      ? addressKeys
          .map((key) => value[key])
          .filter(Boolean)
          .join(', ')
      : '';
  });
  readonly moved = computed(() => {
    const saved = this.saved(),
      point = this.point();
    return !!saved && (saved.lat !== point?.lat || saved.lng !== point?.lng);
  });

  private readonly themes = inject(ThemeService);
  private readonly life = new AbortController();
  private geocoder: Geocoder | null = null;
  private map?: BranchMap;
  private mapTask?: AbortController;
  private searchTask?: AbortController;
  private lookupTask?: AbortController;
  private searchTimer?: ReturnType<typeof setTimeout>;
  private lookupTimer?: ReturnType<typeof setTimeout>;
  /** Último valor escrito por la búsqueda. Si el campo difiere, lo escribió una persona. */
  private readonly filled = new Map<AddressKey, string>();

  constructor() {
    const destroy = inject(DestroyRef);
    destroy.onDestroy(() => {
      this.life.abort();
      this.mapTask?.abort();
      this.stopSearch();
      this.stopLookup();
      this.map?.destroy();
      this.map = undefined;
    });
    afterNextRender(() => {
      const { latitud, longitud } = this.form().controls;
      for (const control of [latitud, longitud])
        control.events.pipe(takeUntilDestroyed(destroy)).subscribe(() => this.readCoordinates());
      this.readCoordinates();
      void this.loadGeocoder();
      void this.startMap();
    });
    effect(() => {
      const theme = this.themes.current();
      this.map?.setTheme(theme);
    });
    effect(() => {
      const busy = this.busy();
      untracked(() => {
        this.map?.setLocked(busy);
        if (!busy) return;
        this.stopLookup();
        this.closeList();
        if (this.lookup() === 'loading') this.lookup.set('idle');
      });
    });
  }

  private readCoordinates() {
    const { latitud, longitud } = this.form().controls;
    this.serverError.set(String(latitud.getError('server') ?? longitud.getError('server') ?? ''));
    // Un rechazo del servidor no borra el marcador: debe seguir visible para corregirlo.
    const usable = [latitud, longitud].every(
      (control) =>
        control.value.trim() && Object.keys(control.errors ?? {}).every((key) => key === 'server'),
    );
    const next = usable ? { lat: Number(latitud.value), lng: Number(longitud.value) } : null;
    const now = this.point();
    if (now?.lat === next?.lat && now?.lng === next?.lng) return;
    this.point.set(next);
    this.map?.setMarker(next);
  }

  private async loadGeocoder() {
    try {
      this.geocoder = await Geocoder.load(this.life.signal);
      this.credit.set(this.geocoder?.credit ?? null);
    } catch {
      /* Sin proveedor se conserva el mapa y la captura manual. */
    }
  }

  async startMap() {
    this.mapTask?.abort();
    this.map?.destroy();
    this.map = undefined;
    const task = (this.mapTask = new AbortController());
    const current = () => !task.signal.aborted;
    this.mapState.set('loading');
    this.incomplete.set(false);
    const fail = () => {
      if (!current()) return;
      task.abort();
      this.map?.destroy();
      this.map = undefined;
      this.mapState.set('error');
    };
    try {
      const { BranchMap } = await import('./branch-map');
      if (!current()) return;
      const map = await BranchMap.create(
        this.canvas().nativeElement,
        this.themes.current(),
        this.point(),
        {
          ready: () => current() && this.mapState.set('ready'),
          failed: fail,
          incomplete: () => current() && this.incomplete.set(true),
          placed: (point) => this.place(point, 'Marcador colocado en el mapa'),
          closer: () =>
            this.hint.set('Acércate hasta distinguir las calles y toca el punto exacto.'),
        },
        task.signal,
      );
      if (!current()) return map.destroy();
      this.map = map;
      map.setTheme(this.themes.current());
      map.setLocked(this.busy());
      map.setMarker(this.point());
      const device = this.device();
      if (device) map.setDevice(device, device.accuracy);
    } catch {
      fail();
    }
  }

  // Búsqueda
  type(value: string) {
    this.query.set(value);
    this.stopSearch();
    this.active.set(-1);
    this.results.set([]);
    if (value.trim().length < 3) {
      this.closeList();
      this.searchState.set('idle');
      return;
    }
    this.searchState.set('loading');
    this.listOpen.set(true);
    this.searchTimer = setTimeout(() => void this.search(), 450);
  }
  async search() {
    const text = this.query().trim();
    if (!this.geocoder || text.length < 3) return;
    this.stopSearch();
    const task = (this.searchTask = new AbortController());
    this.searchState.set('loading');
    this.listOpen.set(true);
    try {
      const near = this.point() ?? this.map?.center ?? { lat: 23.6, lng: -101.5 };
      const places = await this.geocoder.search(text, near, task.signal);
      if (task.signal.aborted) return;
      this.results.set(places);
      this.active.set(places.length ? 0 : -1);
      this.searchState.set('ready');
    } catch (error) {
      if (task.signal.aborted) return;
      this.searchError.set(reason(error));
      this.searchState.set('error');
    }
  }
  searchKey(event: KeyboardEvent) {
    const count = this.results().length;
    if (event.key === 'Enter') {
      // Enter elige un resultado. Nunca envía el formulario de la sucursal.
      event.preventDefault();
      const place = this.listOpen() ? this.results()[this.active()] : undefined;
      if (place) this.pick(place);
      else void this.search();
    } else if (event.key === 'Escape' && (this.listOpen() || this.query())) {
      event.preventDefault();
      event.stopPropagation();
      if (this.listOpen()) this.closeList();
      else this.type('');
    } else if (count && (event.key === 'ArrowDown' || event.key === 'ArrowUp')) {
      event.preventDefault();
      this.listOpen.set(true);
      const step = event.key === 'ArrowDown' ? 1 : -1;
      this.active.update((index) => (index + step + count) % count);
    }
  }
  closeList() {
    this.stopSearch();
    this.listOpen.set(false);
  }
  leaveSearch(event: FocusEvent) {
    const box = event.currentTarget as HTMLElement;
    if (!box.contains(event.relatedTarget as Node | null)) this.closeList();
  }
  pick(place: Place) {
    this.query.set(place.title);
    this.closeList();
    this.dismissDevice();
    this.locationError.set('');
    if (place.precision === 'area') {
      // El centro de una ciudad no es la ubicación de la sucursal.
      this.map?.fly(place, 14);
      this.hint.set('Mapa centrado en ' + place.title + '. Toca el punto exacto de la sucursal.');
      return;
    }
    this.move(place, 'Resultado de la búsqueda');
    this.map?.fly(place, 17);
    if (place.precision === 'street')
      this.hint.set('El marcador está en la calle. Arrástralo hasta la entrada de la sucursal.');
    this.stopLookup();
    this.lookup.set('done');
    this.fill(place.address);
  }

  // Ubicación del dispositivo: solo se consulta al pulsar el botón y no cambia la sucursal.
  locate() {
    if (this.locating() || this.busy()) return;
    this.locationError.set('');
    if (!navigator.geolocation || !isSecureContext) {
      this.locationError.set('Este navegador no permite consultar tu ubicación.');
      return;
    }
    this.locating.set(true);
    navigator.geolocation.getCurrentPosition(
      ({ coords }) => {
        if (this.life.signal.aborted) return;
        this.locating.set(false);
        const device = {
          lat: coords.latitude,
          lng: coords.longitude,
          accuracy: coords.accuracy,
        };
        this.device.set(device);
        this.hint.set('');
        this.map?.setDevice(device, device.accuracy);
      },
      (error) => {
        if (this.life.signal.aborted) return;
        this.locating.set(false);
        this.locationError.set(
          error.code === 1
            ? 'El permiso de ubicación está bloqueado. Actívalo en el navegador o busca la dirección.'
            : error.code === 3
              ? 'Tu ubicación tardó demasiado. Inténtalo de nuevo o busca la dirección.'
              : 'No se pudo obtener tu ubicación. Busca la dirección o coloca el marcador.',
        );
      },
      { enableHighAccuracy: true, timeout: 15000, maximumAge: 0 },
    );
  }
  useDevice() {
    const device = this.device();
    if (!device) return;
    const rough = device.accuracy > 100;
    this.dismissDevice();
    this.place(device, 'Colocado en tu ubicación');
    this.map?.focusMarker();
    if (rough) this.hint.set('Tu ubicación era aproximada. Ajusta el marcador en el mapa.');
  }
  dismissDevice() {
    if (!this.device()) return;
    this.device.set(null);
    this.map?.setDevice(null);
  }

  // Punto de la sucursal
  place(point: Point, source: string) {
    if (this.busy()) return;
    this.move(point, source);
    this.stopLookup();
    if (!this.geocoder) return;
    this.lookup.set('loading');
    this.lookupTimer = setTimeout(() => void this.lookUp(), 800);
  }
  private move(point: Point, source: string) {
    this.hint.set('');
    this.suggestion.set(null);
    this.source.set(source);
    this.write('latitud', point.lat.toFixed(7));
    this.write('longitud', point.lng.toFixed(7));
  }
  private write(key: string, value: string) {
    const control = this.form().controls[key];
    control.markAsDirty();
    control.markAsTouched();
    control.setValue(value);
  }
  async lookUp() {
    const point = this.point();
    if (!point || !this.geocoder) return;
    this.stopLookup();
    const task = (this.lookupTask = new AbortController());
    this.lookup.set('loading');
    try {
      const address = await this.geocoder.reverse(point, task.signal);
      if (task.signal.aborted) return;
      this.lookup.set(address && Object.values(address).some(Boolean) ? 'done' : 'empty');
      this.fill(address ?? { direccion: '', ciudad: '', estado: '', codigo_postal: '' });
    } catch (error) {
      if (task.signal.aborted) return;
      this.lookupError.set(reason(error));
      this.lookup.set('error');
    }
  }

  private fill(address: Address, replace = false) {
    let conflict = false;
    for (const key of addressKeys) {
      const current = this.form().controls[key].value.trim();
      const next = address[key];
      if (next === current) continue;
      const typed = !!current && this.filled.get(key) !== current;
      if (typed && !replace) {
        conflict ||= !!next;
        continue;
      }
      // Un dato automático que ya no corresponde al punto se retira. Uno escrito se conserva.
      if (!next && (typed || !current)) continue;
      this.write(key, next);
      this.filled.set(key, next);
    }
    this.suggestion.set(conflict ? address : null);
  }
  acceptSuggestion() {
    const address = this.suggestion();
    if (address) this.fill(address, true);
  }

  center() {
    const point = this.point();
    if (point) this.map?.fly(point);
  }
  placeAtCenter() {
    this.map?.placeAtCenter();
  }
  clear() {
    this.reset();
    this.write('latitud', '');
    this.write('longitud', '');
  }
  restore() {
    const saved = this.saved();
    if (!saved) return;
    this.reset();
    for (const key of ['latitud', 'longitud']) {
      const control = this.form().controls[key];
      control.reset(control.defaultValue);
    }
    this.map?.fly(saved);
  }
  private reset() {
    this.stopLookup();
    this.lookup.set('idle');
    this.hint.set('');
    this.source.set('');
    this.suggestion.set(null);
  }
  private stopLookup() {
    clearTimeout(this.lookupTimer);
    this.lookupTask?.abort();
  }
  private stopSearch() {
    clearTimeout(this.searchTimer);
    this.searchTask?.abort();
  }
}
