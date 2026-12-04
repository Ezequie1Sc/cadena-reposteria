
import {
  Component,
  computed,
  signal,
  inject,
  HostListener,
} from '@angular/core';

import {
  RouterLink,
  RouterLinkActive,
  RouterOutlet,
} from '@angular/router';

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

  // Estado del menú lateral en escritorio.
  readonly compact = signal(false);

  // Estado del menú lateral en dispositivos móviles.
  readonly mobileOpen = signal(false);

  // Conserva la navegación basada en permisos.
  readonly nav = computed(() =>
    EMPLOYEE_NAV.filter(
      (n) => !n.permission || this.auth.can(n.permission),
    ),
  );

  // Permite cerrar el menú móvil con Escape.
  @HostListener('document:keydown.escape')
  closeMobileMenu(): void {
    this.mobileOpen.set(false);
  }

  // Evita mantener el menú móvil abierto
  // al cambiar al tamaño de escritorio.
  @HostListener('window:resize')
  onResize(): void {
    if (window.innerWidth >= 1050) {
      this.mobileOpen.set(false);
    }
  }
}
