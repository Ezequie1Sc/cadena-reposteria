import { NgTemplateOutlet } from '@angular/common';
import {
  ChangeDetectionStrategy,
  Component,
  ElementRef,
  HostListener,
  computed,
  inject,
  signal,
  viewChild,
} from '@angular/core';
import { toSignal } from '@angular/core/rxjs-interop';
import {
  NavigationEnd,
  Router,
  RouterLink,
  RouterLinkActive,
  RouterOutlet,
} from '@angular/router';
import { filter, map } from 'rxjs';
import { AuthService } from '../../core/auth/auth';
import { ADMIN_GROUPS, ADMIN_NAV } from '../../core/config/navigation';
import { ThemeToggle } from '../../shared/components/theme';
import { NavIcon } from '../../shared/components/icon/icon';

const SIDEBAR_KEY = 'dg.admin.sidebar.collapsed';

@Component({
  selector: 'app-admin-layout',
  changeDetection: ChangeDetectionStrategy.OnPush,
  imports: [
    ThemeToggle,
    NgTemplateOutlet,
    RouterLink,
    RouterLinkActive,
    RouterOutlet,
    NavIcon,
  ],
  templateUrl: './admin-layout.html',
  styleUrl: './admin-layout.css',
})
export class AdminLayout {
  readonly auth = inject(AuthService);
  private readonly router = inject(Router);

  readonly collapsed = signal(this.readCollapsed());
  readonly groups = ADMIN_GROUPS;

  readonly searchOpen = signal(false);
  readonly searchQuery = signal('');

  private readonly drawer = viewChild.required<ElementRef<HTMLDialogElement>>('drawer');
  private readonly searchInput = viewChild<ElementRef<HTMLInputElement>>('searchInput');
  private readonly searchTrigger = viewChild<ElementRef<HTMLButtonElement>>('searchTrigger');

  private readonly url = toSignal(
    this.router.events.pipe(
      filter((event) => event instanceof NavigationEnd),
      map((event) => event.urlAfterRedirects),
    ),
    { initialValue: this.router.url },
  );

  readonly section = computed(() => {
    const segment = this.url().split(/[/?#]/)[2];
    return ADMIN_NAV.find((item) => item.path === segment)?.label ?? 'Resumen';
  });

  readonly searchResults = computed(() => {
    const q = this.normalize(this.searchQuery());
    return ADMIN_NAV.filter((item) => this.normalize(item.label).includes(q));
  });

  private readCollapsed(): boolean {
    try {
      return localStorage.getItem(SIDEBAR_KEY) === 'true';
    } catch {
      return false;
    }
  }

  private normalize(value: string): string {
    return value
      .normalize('NFD')
      .replace(/[\u0300-\u036f]/g, '')
      .toLowerCase()
      .trim();
  }

  toggleCollapsed(): void {
    const next = !this.collapsed();
    this.collapsed.set(next);
    try {
      localStorage.setItem(SIDEBAR_KEY, String(next));
    } catch {
      /* Preferencia opcional */
    }
  }

  openMenu(): void {
    const dialog = this.drawer().nativeElement;
    if (!dialog.open) dialog.showModal();
  }

  closeMenu(): void {
    const dialog = this.drawer().nativeElement;
    if (dialog.open) dialog.close();
  }

  openSearch(): void {
    this.closeMenu();
    this.searchQuery.set('');
    this.searchOpen.set(true);
    setTimeout(() => this.searchInput()?.nativeElement.focus(), 0);
  }

  closeSearch(restoreFocus = true): void {
    this.searchOpen.set(false);
    this.searchQuery.set('');
    if (restoreFocus) {
      this.searchTrigger()?.nativeElement.focus();
    }
  }

  navigateTo(path: string): void {
    this.closeSearch(false);
    this.closeMenu();
    void this.router.navigate(['/admin', path]);
  }

  selectFirstResult(): void {
    const first = this.searchResults()[0];
    if (first) this.navigateTo(first.path);
  }

  @HostListener('document:keydown', ['$event'])
  onKeydown(event: KeyboardEvent): void {
    if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === 'k') {
      event.preventDefault();
      if (this.searchOpen()) {
        this.closeSearch();
      } else {
        this.openSearch();
      }
      return;
    }
    if (event.key === 'Escape' && this.searchOpen()) {
      event.preventDefault();
      this.closeSearch();
    }
  }
}
