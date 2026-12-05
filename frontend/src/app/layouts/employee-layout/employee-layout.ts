
import {
  Component,
  computed,
  signal,
  inject,
  HostListener,
  ElementRef,
  viewChild,
} from '@angular/core';

import {
  Router,
  NavigationEnd,
  RouterLink,
  RouterLinkActive,
  RouterOutlet,
} from '@angular/router';

import { toSignal } from '@angular/core/rxjs-interop';
import { filter, map, startWith } from 'rxjs';

import { ThemeToggle } from '../../shared/components/theme';
import { AuthService } from '../../core/auth/auth';
import { EMPLOYEE_NAV } from '../../core/config/navigation';
import { NavIcon } from '../../shared/components/icon/icon';

@Component({
  selector: 'app-employee-layout',
  imports: [
    ThemeToggle,
    RouterLink,
    RouterLinkActive,
    RouterOutlet,
    NavIcon,
  ],
  templateUrl: './employee-layout.html',
  styleUrl: './employee-layout.css',
})
export class EmployeeLayout {
  readonly auth = inject(AuthService);

  private readonly router = inject(Router);

  readonly searchInput =
    viewChild<ElementRef<HTMLInputElement>>('searchInput');

  readonly searchTrigger =
    viewChild<ElementRef<HTMLButtonElement>>('searchTrigger');

  // Estado de la interfaz.
  readonly compact = signal(this.readSidebarPreference());
  readonly mobileOpen = signal(false);
  readonly searchOpen = signal(false);
  readonly searchQuery = signal('');

  // Navegación autorizada.
  readonly nav = computed(() =>
    EMPLOYEE_NAV.filter(
      (item) =>
        item.path !== 'inicio' &&
        (!item.permission || this.auth.can(item.permission)),
    ),
  );

  // Agrupación de módulos.
  readonly navigationGroups = computed(() => {
    const items = this.nav();

    return [
      {
        label: 'Operación comercial',
        items: items.filter((item) =>
          ['pos', 'cash', 'orders', 'payments', 'deliveries']
            .includes(item.path),
        ),
      },
      {
        label: 'Mi espacio',
        items: items.filter((item) =>
          !['pos', 'cash', 'orders', 'payments', 'deliveries']
            .includes(item.path),
        ),
      },
    ].filter((group) => group.items.length > 0);
  });

  // Ruta actual reactiva.
  readonly currentUrl = toSignal(
    this.router.events.pipe(
      filter(
        (event): event is NavigationEnd =>
          event instanceof NavigationEnd,
      ),
      map((event) => event.urlAfterRedirects),
      startWith(this.router.url),
    ),
    {
      initialValue: this.router.url,
    },
  );

  // Módulo activo.
  readonly currentItem = computed(() => {
    const url = this.currentUrl().split(/[?#]/)[0];

    return this.nav().find((item) => {
      const path = `/empleado/${item.path}`;

      return url === path || url.startsWith(`${path}/`);
    });
  });

  readonly currentPage = computed(
    () => this.currentItem()?.label ?? 'Operaciones',
  );

  // Datos reales del empleado.
  readonly fullName = computed(() => {
    const user = this.auth.user();

    return [
      user?.nombre,
      user?.apellido,
    ].filter(Boolean).join(' ') || 'Empleado';
  });

  readonly initials = computed(() => {
    const user = this.auth.user();

    return (
      `${user?.nombre?.charAt(0) ?? ''}` +
      `${user?.apellido?.charAt(0) ?? ''}`
    ).toUpperCase() || 'E';
  });

  readonly branchName = computed(() => {
    const id = this.auth.user()?.sucursal_id;

    return id
      ? `Sucursal ${id}`
      : 'Sin sucursal asignada';
  });

  // Búsqueda de módulos autorizados.
  readonly searchResults = computed(() => {
    const query = this.normalize(this.searchQuery());

    return this.nav().filter((item) =>
      this.normalize(item.label).includes(query),
    );
  });

  private normalize(value: string): string {
    return value
      .normalize('NFD')
      .replace(/[\u0300-\u036f]/g, '')
      .toLowerCase()
      .trim();
  }

  // Preferencia persistente del menú lateral.
  private readSidebarPreference(): boolean {
    try {
      return localStorage.getItem(
        'dg.employee.sidebar.compact',
      ) === 'true';
    } catch {
      return false;
    }
  }

  toggleSidebar(): void {
    const next = !this.compact();

    this.compact.set(next);

    try {
      localStorage.setItem(
        'dg.employee.sidebar.compact',
        String(next),
      );
    } catch {
      // La navegación sigue funcionando sin almacenamiento local.
    }
  }

  openSearch(): void {
    this.mobileOpen.set(false);
    this.searchQuery.set('');
    this.searchOpen.set(true);

    setTimeout(() => {
      this.searchInput()?.nativeElement.focus();
    }, 0);
  }

  closeSearch(restoreFocus = true): void {
    this.searchOpen.set(false);
    this.searchQuery.set('');

    if (restoreFocus) {
      this.searchTrigger()?.nativeElement.focus();
    }
  }

  navigateTo(path: string): void {
    // Solo permite módulos autorizados.
    if (!this.nav().some((item) => item.path === path)) {
      return;
    }

    this.closeSearch(false);
    this.mobileOpen.set(false);

    void this.router.navigate(['/empleado', path]);
  }

  selectFirstResult(): void {
    const first = this.searchResults()[0];

    if (first) {
      this.navigateTo(first.path);
    }
  }

  // Atajo de teclado para buscar módulos.
  @HostListener('document:keydown', ['$event'])
  handleKeyboard(event: KeyboardEvent): void {
    if (
      (event.ctrlKey || event.metaKey) &&
      event.key.toLowerCase() === 'k'
    ) {
      event.preventDefault();

      if (this.searchOpen()) {
        this.closeSearch();
      } else {
        this.openSearch();
      }

      return;
    }

    if (event.key === 'Escape') {
      if (this.searchOpen()) {
        this.closeSearch();
      } else {
        this.mobileOpen.set(false);
      }
    }
  }

  @HostListener('window:resize')
  onResize(): void {
    if (window.innerWidth >= 1050) {
      this.mobileOpen.set(false);
    }
  }
}
