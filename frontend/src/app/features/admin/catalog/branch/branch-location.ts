import {
  Component,
  DestroyRef,
  ElementRef,
  Injector,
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
  metersBetween,
} from './geocoder';
import { cityIcon, locateIcon, pinIcon, postalIcon, stateIcon } from './icons';

const reasons: Record<GeocodingError['kind'], string> = {
  offline: 'Sin conexión a internet.',
  limit: 'El servicio de direcciones recibió demasiadas consultas.',
  provider: 'El servicio de direcciones no respondió.',
};
const blank: Address = { direccion: '', ciudad: '', estado: '', codigo_postal: '' };
const reason = (error: unknown) =>
  error instanceof GeocodingError ? reasons[error.kind] : reasons.provider;

/** Diferencia menor que un paso: es el mismo lugar. */
const together = (a: Point | null, b: Point | null) => !!a && !!b && metersBetween(a, b) < 1;
const describe = (address: Address | null) =>
  address
    ? addressKeys
        .map((key) => address[key])
        .filter(Boolean)
        .join(', ')
    : '';

/**
 * El marcador está fijo en el centro y la persona mueve el mapa. Al confirmar se escriben las
 * coordenadas y la dirección en el formulario. Nunca guarda datos por su cuenta.
 */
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
  readonly confirmButton = viewChild('confirmButton', { read: ElementRef<HTMLElement> });
  readonly canvas = viewChild.required<ElementRef<HTMLElement>>('canvas');
  readonly mapState = signal<'loading' | 'ready' | 'error'>('loading');
  readonly incomplete = signal(false);
  /** Ubicación confirmada: la que se guardará. */
  readonly point = signal<Point | null>(null);
  /** Lugar bajo el marcador que todavía no se confirma. */
  readonly candidate = signal<Point | null>(null);
  readonly moving = signal(false);
  readonly hint = signal('');
  readonly serverError = signal('');

  readonly credit = signal<{ name: string; url: string } | null>(null);
  readonly query = signal('');
  readonly results = signal<Place[]>([]);
  readonly active = signal(-1);
  readonly searchState = signal<'idle' | 'loading' | 'ready' | 'error'>('idle');
  readonly searchError = signal('');
  readonly listOpen = signal(false);
  /** El proveedor no admite consultas mientras se escribe: hay que pedir la búsqueda. */
  readonly onDemand = signal(false);

  readonly locating = signal(false);
  readonly locationError = signal('');

  readonly lookup = signal<'idle' | 'loading' | 'done' | 'empty' | 'error'>('idle');
  readonly lookupError = signal('');
  readonly suggestion = signal<Address | null>(null);
  readonly suggestionText = computed(() => describe(this.suggestion()));
  readonly street = signal('');
  readonly found = signal<Address | null>(null);
  readonly foundText = computed(() => describe(this.found()));
  readonly moved = computed(() => {
    const saved = this.saved(),
      point = this.point();
    return !!saved && (saved.lat !== point?.lat || saved.lng !== point?.lng);
  });

  private readonly injector = inject(Injector);
  private readonly themes = inject(ThemeService);
  private readonly life = new AbortController();
  private geocoder: Geocoder | null = null;
  private map?: BranchMap;
  private mapTask?: AbortController;
  private searchTask?: AbortController;
  private lookupTask?: AbortController;
  private searchTimer?: ReturnType<typeof setTimeout>;
  /** Punto al que corresponde la dirección encontrada o en consulta. */
  private target: Point | null = null;
  /** Último reposo del mapa: un cambio de tamaño no cuenta como elegir otro lugar. */
  private rest: Point | null = null;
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
  }

  private async loadGeocoder() {
    try {
      this.geocoder = await Geocoder.load(this.life.signal);
      this.credit.set(this.geocoder?.credit ?? null);
      this.onDemand.set(!!this.geocoder && !this.geocoder.typeahead);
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
          moving: () => current() && this.moving.set(true),
          settled: (center) => current() && this.settle(center),
        },
        task.signal,
      );
      if (!current()) return map.destroy();
      this.map = map;
      map.setTheme(this.themes.current());
      map.setLocked(this.busy());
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
    if (value.trim().length < 3 || !this.geocoder?.typeahead) {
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
      const places = await this.geocoder.search(text, task.signal);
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
    this.locationError.set('');
    this.hint.set('');
    if (place.precision === 'area') {
      // El centro de una ciudad no es la ubicación de la sucursal.
      this.stopLookup();
      this.lookup.set('idle');
      this.found.set(null);
      this.target = place;
      this.rest = null;
      this.map?.fly(place, place.wide ? 13 : 16);
      this.hint.set(
        this.map
          ? 'Mapa centrado en ' + place.title + '. Acércalo hasta la entrada de la sucursal.'
          : 'Busca también la calle para ubicar la sucursal.',
      );
      return;
    }
    if (this.mapState() === 'ready' && place.precision === 'street')
      this.hint.set('Mueve el mapa hasta la entrada exacta de la sucursal.');
    this.propose(place, place.address);
  }

  // Ubicación del dispositivo: solo se consulta al pulsar el botón y hay que confirmarla.
  locate() {
    if (this.locating() || this.busy()) return;
    this.locationError.set('');
    this.hint.set('');
    if (!navigator.geolocation || !isSecureContext) {
      this.locationError.set('Este navegador no permite consultar tu ubicación.');
      return;
    }
    this.locating.set(true);
    navigator.geolocation.getCurrentPosition(
      ({ coords }) => {
        if (this.life.signal.aborted) return;
        this.locating.set(false);
        const rough = coords.accuracy > 100;
        const here = { lat: coords.latitude, lng: coords.longitude };
        if (rough) {
          const margin =
            coords.accuracy < 1000
              ? Math.round(coords.accuracy) + ' m'
              : (coords.accuracy / 1000).toLocaleString('es-MX', { maximumFractionDigits: 1 }) +
                ' km';
          this.hint.set(
            'Ubicación aproximada (±' +
              margin +
              '). Mueve el mapa hasta la entrada de la sucursal.',
          );
          if (this.mapState() !== 'ready') return;
        }
        this.map?.setDevice(here, coords.accuracy);
        this.propose(here);
      },
      (error) => {
        if (this.life.signal.aborted) return;
        this.locating.set(false);
        this.locationError.set(
          error.code === 1
            ? 'El permiso de ubicación está bloqueado. Actívalo en el navegador o busca la dirección.'
            : error.code === 3
              ? 'Tu ubicación tardó demasiado. Inténtalo de nuevo o busca la dirección.'
              : 'No se pudo obtener tu ubicación. Busca la dirección o mueve el mapa.',
        );
      },
      { enableHighAccuracy: true, timeout: 15000, maximumAge: 0 },
    );
  }

  /** Lleva el marcador al lugar. Sin mapa no hay nada que ajustar y se usa directamente. */
  private propose(point: Point, address: Address | null = null) {
    this.stopLookup();
    this.target = point;
    this.found.set(address);
    this.lookup.set(address ? 'done' : 'idle');
    this.rest = null;
    if (this.map) return this.map.fly(point);
    this.candidate.set(point);
    this.confirm();
  }
  private settle(center: Point | null) {
    this.moving.set(false);
    if (this.busy()) return;
    if (together(center, this.rest)) return;
    this.rest = center;
    if (!center || together(center, this.point())) {
      this.candidate.set(null);
      // Se buscó de nuevo el lugar ya confirmado: solo falta su dirección.
      const found = this.found();
      if (center && found && together(center, this.target)) this.fill(found);
      return;
    }
    this.candidate.set(center);
    this.suggestion.set(null);
    const expected = together(center, this.target);
    if (expected && this.found()) return;
    if (!expected) this.hint.set('');
    // La dirección se consulta al confirmar, no en cada movimiento del mapa.
    this.stopLookup();
    this.target = center;
    this.found.set(null);
    this.lookup.set('idle');
  }

  confirm() {
    const point = this.candidate();
    if (!point || this.busy()) return;
    this.hint.set('');
    this.write('latitud', point.lat.toFixed(7));
    this.write('longitud', point.lng.toFixed(7));
    this.candidate.set(null);
    this.target = point;
    this.street.set('');
    if (this.found()) this.fill(this.found()!);
    else if (this.geocoder) void this.lookUp();
    else this.useStreet(point);
  }
  closer() {
    this.map?.closer();
  }
  discard() {
    this.stopLookup();
    this.lookup.set('idle');
    this.hint.set('');
    this.candidate.set(null);
    const point = this.point();
    if (point) this.map?.fly(point);
  }
  /** Evita guardar sin el lugar que la persona ya eligió. Devuelve true si falta confirmarlo. */
  askConfirmation() {
    if (!this.candidate()) return false;
    this.hint.set('Confirma la ubicación del mapa o descártala para continuar.');
    // El botón se habilita cuando el formulario termina el intento de guardar.
    setTimeout(() =>
      afterNextRender(
        () => {
          const button = this.confirmButton()?.nativeElement;
          button?.focus({ preventScroll: true });
          button?.scrollIntoView({ block: 'center' });
        },
        { injector: this.injector },
      ),
    );
    return true;
  }
  private write(key: string, value: string) {
    const control = this.form().controls[key];
    control.markAsDirty();
    control.markAsTouched();
    control.setValue(value);
  }
  async lookUp() {
    const point = this.target;
    if (!point || !this.geocoder) return;
    this.stopLookup();
    const task = (this.lookupTask = new AbortController());
    this.lookup.set('loading');
    try {
      const address = await this.geocoder.reverse(point, task.signal);
      if (task.signal.aborted) return;
      const some = !!address && Object.values(address).some(Boolean);
      this.found.set(some ? address : null);
      this.lookup.set(some ? 'done' : 'empty');
      if (!together(point, this.point())) return;
      if (some) this.fill(address);
      else this.useStreet(point);
    } catch (error) {
      if (task.signal.aborted) return;
      this.lookupError.set(reason(error));
      this.lookup.set('error');
      if (together(point, this.point())) this.useStreet(point);
    }
  }

  /** Sin respuesta del proveedor queda un dato cierto: la calle que ya muestra el mapa. */
  private useStreet(point: Point) {
    const street = this.map?.streetAt(point) ?? '';
    this.street.set(street);
    this.fill({ ...blank, direccion: street });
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
    this.candidate.set(null);
    this.found.set(null);
    this.stopLookup();
    this.lookup.set('idle');
    this.hint.set('');
    this.suggestion.set(null);
  }
  private stopLookup() {
    this.lookupTask?.abort();
  }
  private stopSearch() {
    clearTimeout(this.searchTimer);
    this.searchTask?.abort();
  }
}
