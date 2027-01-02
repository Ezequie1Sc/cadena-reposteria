import { Component, ElementRef, afterRenderEffect, inject, signal, viewChild } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { ActivatedRoute, NavigationEnd, Router, RouterLink } from '@angular/router';
import { ReactiveFormsModule } from '@angular/forms';
import { NavIcon } from '../../shared/components/icon/icon';
import { AccessPage } from './access';
import { LoginPage } from './login/login';

// La activación comparte el formulario y sus validadores con la vista de recuperación.
@Component({
  selector: 'app-activation',
  imports: [ReactiveFormsModule, RouterLink, NavIcon],
  templateUrl: './activation.html',
  styleUrl: './portal-form.css',
})
class ActivationForm extends AccessPage {}

@Component({
  imports: [ActivationForm, LoginPage],
  templateUrl: './portal.html',
  styleUrl: './login/login.css',
})
export class AuthPortal {
  private readonly route = inject(ActivatedRoute);
  private readonly scene = viewChild.required<ElementRef<HTMLElement>>('scene');
  switching = false;
  readonly activation = signal(this.isActivation());

  constructor() {
    inject(Router)
      .events.pipe(takeUntilDestroyed())
      .subscribe((event) => {
        if (event instanceof NavigationEnd && this.activation() !== this.isActivation()) {
          this.switching = true;
          this.activation.set(this.isActivation());
        }
      });

    afterRenderEffect(() => {
      this.scene().nativeElement.querySelector('h1')?.focus();
    });
  }

  private isActivation() {
    return this.route.snapshot.firstChild?.routeConfig?.path === 'activar';
  }
}
