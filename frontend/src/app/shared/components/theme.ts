import {
  ChangeDetectionStrategy,
  Component,
  ElementRef,
  HostListener,
  computed,
  inject,
  signal,
} from '@angular/core';
import {
  LucideCheck,
  LucideChevronDown,
  LucideCoffee,
  LucideDynamicIcon,
  LucideMoon,
  LucidePalette,
  LucideSun,
  type LucideIcon,
} from '@lucide/angular';
import {
  ThemeId,
  ThemeService,
  applyThemeToDocument,
  readStoredTheme,
} from '../../core/theme/theme.service';

export function applyTheme(): void {
  applyThemeToDocument(readStoredTheme(), false);
}

@Component({
  selector: 'dg-theme',
  imports: [LucideDynamicIcon],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <div class="theme-picker">
      <button
        type="button"
        class="theme-trigger"
        [attr.aria-expanded]="open()"
        aria-haspopup="menu"
        aria-label="Cambiar tema visual"
        [attr.title]="'Tema actual: ' + activeOption().label"
        (click)="toggleMenu()"
        (keydown.arrowdown)="openAndFocus($event)"
      >
        <svg [lucideIcon]="iconFor(theme.current())" [size]="16" aria-hidden="true"></svg>
        <span class="theme-trigger-label">{{ activeOption().label }}</span>
        <svg
          class="theme-chevron"
          [class.rotated]="open()"
          [lucideIcon]="chevronIcon"
          [size]="14"
          aria-hidden="true"
        ></svg>
      </button>

      @if (open()) {
        <div
          class="theme-menu"
          role="menu"
          aria-label="Seleccionar apariencia"
          (keydown)="onMenuKeydown($event)"
        >
          <p class="theme-menu-heading">Apariencia</p>
          @for (opt of theme.options; track opt.id) {
            <button
              type="button"
              role="menuitemradio"
              class="theme-option"
              [class.selected]="theme.current() === opt.id"
              [attr.aria-checked]="theme.current() === opt.id"
              (click)="select(opt.id)"
            >
              <span class="theme-option-icon" aria-hidden="true">
                <svg [lucideIcon]="iconFor(opt.id)" [size]="15"></svg>
              </span>

              <span class="theme-option-copy">
                <strong>{{ opt.label }}</strong>
                <small>{{ opt.description }}</small>
              </span>

              <span class="theme-swatches" aria-hidden="true">
                @for (color of opt.swatches; track $index) {
                  <i [style.background]="color"></i>
                }
              </span>

              <span class="theme-check" aria-hidden="true">
                @if (theme.current() === opt.id) {
                  <svg [lucideIcon]="checkIcon" [size]="14"></svg>
                }
              </span>
            </button>
          }
        </div>
      }
    </div>
  `,
  styles: [
    `
      :host {
        display: inline-block;
        position: relative;
      }
      .theme-picker {
        position: relative;
      }
      .theme-trigger {
        display: inline-flex;
        align-items: center;
        gap: 7px;
        height: 36px;
        padding: 0 10px;
        border: 1px solid var(--border);
        border-radius: var(--radius-sm);
        background: var(--surface);
        color: var(--text);
        font-size: 0.78rem;
        font-weight: 550;
        white-space: nowrap;
        transition:
          background-color var(--dur-micro) ease,
          border-color var(--dur-micro) ease;
      }
      .theme-trigger:hover {
        background: var(--surface-soft);
        border-color: var(--border-strong);
      }
      .theme-chevron {
        color: var(--muted);
        transition: transform var(--dur-micro) var(--ease-out);
      }
      .theme-chevron.rotated {
        transform: rotate(180deg);
      }
      .theme-menu {
        position: absolute;
        top: calc(100% + 8px);
        right: 0;
        z-index: 60;
        width: 248px;
        padding: 6px;
        background: var(--surface);
        color: var(--text);
        border: 1px solid var(--border);
        border-radius: var(--radius-lg);
        box-shadow: var(--shadow-lg);
        animation: dg-scale-in var(--dur-control) var(--ease-out) both;
        transform-origin: top right;
      }
      .theme-menu-heading {
        margin: 4px 8px 6px;
        font-size: 0.68rem;
        font-weight: 620;
        letter-spacing: 0.06em;
        text-transform: uppercase;
        color: var(--muted);
      }
      .theme-option {
        display: flex;
        align-items: center;
        gap: 10px;
        width: 100%;
        padding: 8px 9px;
        border: 1px solid transparent;
        border-radius: var(--radius-sm);
        background: transparent;
        color: var(--text);
        text-align: left;
        transition:
          background-color var(--dur-micro) ease,
          border-color var(--dur-micro) ease;
      }
      .theme-option:hover,
      .theme-option:focus-visible {
        background: var(--surface-soft);
      }
      .theme-option.selected {
        background: var(--soft-accent);
        border-color: var(--border);
      }
      .theme-option-icon {
        display: grid;
        place-items: center;
        width: 28px;
        height: 28px;
        flex-shrink: 0;
        border-radius: var(--radius-xs);
        background: var(--surface);
        border: 1px solid var(--border);
        color: var(--text);
      }
      .theme-option-copy {
        display: grid;
        gap: 1px;
        flex: 1;
        min-width: 0;
      }
      .theme-option-copy strong {
        font-size: 0.8rem;
        font-weight: 600;
        line-height: 1.25;
      }
      .theme-option-copy small {
        font-size: 0.69rem;
        color: var(--muted);
        line-height: 1.25;
      }
      .theme-swatches {
        display: inline-flex;
        align-items: center;
        gap: 3px;
        flex-shrink: 0;
      }
      .theme-swatches i {
        display: block;
        width: 10px;
        height: 10px;
        border-radius: 999px;
        border: 1px solid rgb(128 128 128 / 30%);
      }
      .theme-check {
        display: grid;
        place-items: center;
        width: 16px;
        height: 16px;
        color: var(--accent);
        flex-shrink: 0;
      }
      @media (max-width: 640px) {
        .theme-trigger-label,
        .theme-chevron {
          display: none;
        }
        .theme-trigger {
          width: 36px;
          padding: 0;
          justify-content: center;
        }
      }
    `,
  ],
})
export class ThemeToggle {
  readonly theme = inject(ThemeService);
  private readonly host = inject<ElementRef<HTMLElement>>(ElementRef);

  readonly open = signal(false);
  readonly activeOption = computed(() => this.theme.optionFor(this.theme.current()));

  readonly checkIcon = LucideCheck;
  readonly chevronIcon = LucideChevronDown;

  private readonly icons: Record<ThemeId, LucideIcon> = {
    light: LucideSun,
    dark: LucideMoon,
    cocoa: LucideCoffee,
    burgundy: LucidePalette,
  };

  iconFor(id: ThemeId): LucideIcon {
    return this.icons[id];
  }

  toggleMenu(): void {
    this.open.update((v) => !v);
  }

  openAndFocus(event: Event): void {
    event.preventDefault();
    this.open.set(true);
    setTimeout(() => {
      const first = this.host.nativeElement.querySelector<HTMLButtonElement>('.theme-option');
      first?.focus();
    }, 0);
  }

  select(id: ThemeId): void {
    this.theme.setTheme(id);
    this.open.set(false);
  }

  onMenuKeydown(event: KeyboardEvent): void {
    const buttons = Array.from(
      this.host.nativeElement.querySelectorAll<HTMLButtonElement>('.theme-option'),
    );
    const index = buttons.indexOf(document.activeElement as HTMLButtonElement);
    if (event.key === 'Escape') {
      event.preventDefault();
      this.open.set(false);
      this.host.nativeElement.querySelector<HTMLButtonElement>('.theme-trigger')?.focus();
    } else if (event.key === 'ArrowDown') {
      event.preventDefault();
      buttons[(index + 1) % buttons.length]?.focus();
    } else if (event.key === 'ArrowUp') {
      event.preventDefault();
      buttons[(index - 1 + buttons.length) % buttons.length]?.focus();
    }
  }

  @HostListener('document:click', ['$event'])
  onOutsideClick(event: MouseEvent): void {
    if (this.open() && !this.host.nativeElement.contains(event.target as Node)) {
      this.open.set(false);
    }
  }
}
