import { ChangeDetectionStrategy, Component, computed, input } from '@angular/core';

export type MascotVariant =
  | 'processing'
  | 'verifying'
  | 'pending'
  | 'success'
  | 'rejected'
  | 'error'
  | 'empty-cart'
  | 'no-results'
  | 'loading';

@Component({
  selector: 'dg-mascot',
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <div
      class="mascot-wrap"
      [class]="'mascot-wrap size-' + size() + ' state-' + variant()"
      [class.is-animated]="animated()"
      aria-hidden="true"
    >
      <svg class="mascot-svg" viewBox="0 0 180 156" fill="none" xmlns="http://www.w3.org/2000/svg">
        <!-- Sombra inferior -->
        <ellipse class="mascot-shadow" cx="84" cy="144" rx="44" ry="7" fill="currentColor" opacity="0.14" />

        <g class="mascot-body">
          <!-- Brazo izquierdo -->
          <path
            class="mascot-arm-left"
            d="M46 96 C32 98 28 112 37 118"
            stroke="#593B2C"
            stroke-width="7.5"
            stroke-linecap="round"
          />

          <!-- Base cupcake (capacillo caramelo con pliegues) -->
          <path
            d="M45 92 L54 134 C55 138 59 140 64 140 H102 C107 140 111 138 112 134 L121 92 Z"
            fill="#C79873"
            stroke="#422C20"
            stroke-width="2.2"
            stroke-linejoin="round"
          />
          <path d="M62 94 L66 138" stroke="#A67652" stroke-width="2" stroke-linecap="round" />
          <path d="M75 94 L77 139" stroke="#A67652" stroke-width="2" stroke-linecap="round" />
          <path d="M90 94 L89 139" stroke="#A67652" stroke-width="2" stroke-linecap="round" />
          <path d="M103 94 L100 138" stroke="#A67652" stroke-width="2" stroke-linecap="round" />

          <!-- Betún crema esponjoso -->
          <path
            d="M42 93 C34 86 36 72 47 68 C45 55 58 44 72 46 C78 39 90 39 96 46 C110 44 123 55 121 68 C132 72 134 86 126 93 C118 98 106 96 98 97 C89 99 77 99 68 97 C60 96 49 98 42 93 Z"
            fill="#F9EFE3"
            stroke="#422C20"
            stroke-width="2.2"
            stroke-linejoin="round"
          />

          <!-- Gorro de chef blanco -->
          <g class="chef-hat">
            <path
              d="M64 47 C55 44 54 31 64 29 C65 20 76 17 84 22 C92 17 103 20 104 29 C114 31 113 44 104 47 Z"
              fill="#FFFFFF"
              stroke="#422C20"
              stroke-width="2.1"
              stroke-linejoin="round"
            />
            <rect
              x="64"
              y="44"
              width="40"
              height="10"
              rx="3"
              fill="#FFFFFF"
              stroke="#422C20"
              stroke-width="2.1"
            />
          </g>

          <!-- Expresión facial -->
          <g class="mascot-face">
            <!-- Mejillas -->
            <ellipse cx="62" cy="83" rx="4.5" ry="2.6" fill="#E8A99A" opacity="0.65" />
            <ellipse cx="104" cy="83" rx="4.5" ry="2.6" fill="#E8A99A" opacity="0.65" />

            <!-- Ojos con parpadeo -->
            <g class="mascot-eyes">
              @if (variant() === 'success') {
                <path d="M67 76 Q71 71 75 76" stroke="#38251C" stroke-width="2.6" stroke-linecap="round" />
                <path d="M91 76 Q95 71 99 76" stroke="#38251C" stroke-width="2.6" stroke-linecap="round" />
              } @else {
                <ellipse cx="71" cy="76" rx="3.2" ry="4" fill="#38251C" />
                <ellipse cx="95" cy="76" rx="3.2" ry="4" fill="#38251C" />
                <circle cx="72" cy="74.5" r="1.1" fill="#FFFFFF" />
                <circle cx="96" cy="74.5" r="1.1" fill="#FFFFFF" />
              }
            </g>

            <!-- Boca según estado -->
            @if (variant() === 'rejected' || variant() === 'error') {
              <path d="M78 86 Q83 82 88 86" stroke="#38251C" stroke-width="2.4" stroke-linecap="round" />
            } @else if (variant() === 'empty-cart' || variant() === 'no-results') {
              <path d="M79 84 Q83 86 87 84" stroke="#38251C" stroke-width="2.2" stroke-linecap="round" />
            } @else {
              <path d="M77 83 Q83 89 89 83" stroke="#38251C" stroke-width="2.4" stroke-linecap="round" />
            }
          </g>

          <!-- Brazo derecho + Terminal de pago (en estados de pago/carga) -->
          @if (showTerminal()) {
            <g class="mascot-terminal-group">
              <path
                d="M119 96 C127 96 131 101 132 106"
                stroke="#593B2C"
                stroke-width="7"
                stroke-linecap="round"
              />
              <!-- Cuerpo de terminal -->
              <rect
                x="124"
                y="84"
                width="36"
                height="50"
                rx="7"
                transform="rotate(8 142 109)"
                fill="#523E35"
                stroke="#2E2019"
                stroke-width="2"
              />
              <!-- Pantalla de terminal -->
              <rect
                x="130"
                y="90"
                width="24"
                height="16"
                rx="3"
                transform="rotate(8 142 109)"
                [attr.fill]="screenFill()"
              />
              <!-- Línea de escaneo animada -->
              @if (isScanning()) {
                <line
                  class="terminal-scan"
                  x1="132"
                  y1="97"
                  x2="152"
                  y2="99.5"
                  stroke="#FFFFFF"
                  stroke-width="2"
                  stroke-linecap="round"
                />
              }
              <!-- Teclado terminal -->
              <g transform="rotate(8 142 109)" fill="#D8C3AD">
                <rect x="131" y="111" width="5" height="4" rx="1" />
                <rect x="139" y="111" width="5" height="4" rx="1" />
                <rect x="147" y="111" width="5" height="4" rx="1" />
                <rect x="131" y="118" width="5" height="4" rx="1" />
                <rect x="139" y="118" width="5" height="4" rx="1" />
                <rect x="147" y="118" width="5" height="4" rx="1" />
                <rect x="131" y="125" width="21" height="4" rx="1.5" [attr.fill]="terminalAccent()" />
              </g>
            </g>
          }
        </g>
      </svg>

      @if (showDots()) {
        <div class="mascot-dots">
          <span></span>
          <span></span>
          <span></span>
        </div>
      }
    </div>
  `,
  styles: [
    `
      :host {
        display: inline-grid;
        place-items: center;
      }
      .mascot-wrap {
        display: grid;
        justify-items: center;
        gap: 10px;
        color: var(--text);
      }
      .size-sm .mascot-svg {
        width: 88px;
        height: auto;
      }
      .size-md .mascot-svg {
        width: 128px;
        height: auto;
      }
      .size-lg .mascot-svg {
        width: 156px;
        height: auto;
      }
      .is-animated .mascot-body {
        animation: mascot-bob 2.6s ease-in-out infinite;
        transform-origin: center;
      }
      .is-animated .mascot-shadow {
        animation: mascot-shadow-pulse 2.6s ease-in-out infinite;
        transform-origin: 84px 144px;
      }
      .is-animated .mascot-eyes {
        animation: mascot-blink 4.2s ease-in-out infinite;
        transform-origin: 83px 76px;
      }
      .is-animated .mascot-terminal-group {
        animation: mascot-arm 2.2s ease-in-out infinite;
        transform-origin: 120px 100px;
      }
      .is-animated .terminal-scan {
        animation: terminal-scan-move 1.4s ease-in-out infinite;
      }
      .mascot-dots {
        display: inline-flex;
        align-items: center;
        gap: 7px;
      }
      .mascot-dots span {
        width: 7px;
        height: 7px;
        border-radius: 999px;
        background: var(--accent);
        opacity: 0.35;
      }
      .is-animated .mascot-dots span {
        animation: mascot-dot 1.2s ease-in-out infinite;
      }
      .is-animated .mascot-dots span:nth-child(2) {
        animation-delay: 180ms;
      }
      .is-animated .mascot-dots span:nth-child(3) {
        animation-delay: 360ms;
      }

      @keyframes mascot-bob {
        0%, 100% { transform: translateY(0); }
        50% { transform: translateY(-6px); }
      }
      @keyframes mascot-shadow-pulse {
        0%, 100% { transform: scaleX(1); opacity: 0.14; }
        50% { transform: scaleX(0.86); opacity: 0.09; }
      }
      @keyframes mascot-blink {
        0%, 44%, 48%, 100% { transform: scaleY(1); }
        46% { transform: scaleY(0.12); }
      }
      @keyframes mascot-arm {
        0%, 100% { transform: rotate(0deg); }
        50% { transform: rotate(-4deg); }
      }
      @keyframes terminal-scan-move {
        0%, 100% { transform: translateY(-3px); opacity: 0.9; }
        50% { transform: translateY(5px); opacity: 0.45; }
      }
      @keyframes mascot-dot {
        0%, 80%, 100% { opacity: 0.3; transform: translateY(0); }
        40% { opacity: 1; transform: translateY(-3px); }
      }
      @media (prefers-reduced-motion: reduce) {
        .mascot-body,
        .mascot-shadow,
        .mascot-eyes,
        .mascot-terminal-group,
        .terminal-scan,
        .mascot-dots span {
          animation: none !important;
        }
      }
    `,
  ],
})
export class DulceMascotComponent {
  readonly variant = input<MascotVariant>('verifying');
  readonly size = input<'sm' | 'md' | 'lg'>('md');
  readonly animated = input(true);

  readonly showTerminal = computed(() =>
    ['processing', 'verifying', 'pending', 'rejected', 'error'].includes(this.variant()),
  );

  readonly isScanning = computed(() =>
    this.animated() && ['processing', 'verifying', 'loading'].includes(this.variant()),
  );

  readonly showDots = computed(() =>
    this.animated() && ['processing', 'verifying', 'loading'].includes(this.variant()),
  );

  readonly screenFill = computed(() => {
    switch (this.variant()) {
      case 'rejected':
      case 'error':
        return '#F4B4AE';
      case 'pending':
        return '#F6DFA8';
      default:
        return '#B9DEC9';
    }
  });

  readonly terminalAccent = computed(() => {
    switch (this.variant()) {
      case 'rejected':
      case 'error':
        return '#D96B62';
      case 'pending':
        return '#D9A441';
      default:
        return '#4AA878';
    }
  });
}
