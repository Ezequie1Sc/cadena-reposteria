import { Injectable, signal } from '@angular/core';

export type ThemeId = 'light' | 'dark' | 'cocoa' | 'burgundy';

export interface ThemeOption {
  readonly id: ThemeId;
  readonly label: string;
  readonly description: string;
  readonly swatches: readonly [string, string, string];
  readonly metaColor: string;
}

export const THEME_OPTIONS: readonly ThemeOption[] = [
  {
    id: 'light',
    label: 'Claro',
    description: 'Blanco minimalista',
    swatches: ['#fafafa', '#ffffff', '#171717'],
    metaColor: '#fafafa',
  },
  {
    id: 'dark',
    label: 'Oscuro',
    description: 'Obsidiana de alto contraste',
    swatches: ['#09090b', '#18181b', '#fafafa'],
    metaColor: '#09090b',
  },
  {
    id: 'cocoa',
    label: 'Café',
    description: 'Cacao, crema y caramelo',
    swatches: ['#f0e7dc', '#38251c', '#79513a'],
    metaColor: '#f0e7dc',
  },
  {
    id: 'burgundy',
    label: 'Borgoña',
    description: 'Borgoña, cereza y acentos cálidos',
    swatches: ['#faf7f7', '#6d0d1a', '#8b1e2d'],
    metaColor: '#faf7f7',
  },
];

const STORAGE_KEY = 'dg-theme';

export function readStoredTheme(): ThemeId {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (raw === 'dark' || raw === 'cocoa' || raw === 'burgundy' || raw === 'light') {
      return raw;
    }
  } catch {
    /* Almacenamiento opcional */
  }
  return 'light';
}

export function applyThemeToDocument(theme: ThemeId, animate = false): void {
  const root = document.documentElement;
  if (animate) {
    root.classList.add('dg-theme-transition');
    window.setTimeout(() => root.classList.remove('dg-theme-transition'), 240);
  }
  root.dataset['theme'] = theme;
  const meta = document.querySelector('meta[name="theme-color"]');
  const option = THEME_OPTIONS.find((item) => item.id === theme) ?? THEME_OPTIONS[0];
  if (meta) {
    meta.setAttribute('content', option.metaColor);
  }
}

@Injectable({ providedIn: 'root' })
export class ThemeService {
  readonly options = THEME_OPTIONS;
  readonly current = signal<ThemeId>(readStoredTheme());

  setTheme(next: ThemeId): void {
    if (this.current() === next && document.documentElement.dataset['theme'] === next) {
      return;
    }
    this.current.set(next);
    applyThemeToDocument(next, true);
    try {
      localStorage.setItem(STORAGE_KEY, next);
    } catch {
      /* Disponible durante esta sesión */
    }
  }

  optionFor(id: ThemeId): ThemeOption {
    return this.options.find((item) => item.id === id) ?? this.options[0];
  }
}
