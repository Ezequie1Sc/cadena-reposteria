import {ReauthDialog} from './core/auth/reauth';
import { Component } from '@angular/core';
import { RouterOutlet } from '@angular/router';
import { ToastComponent } from './shared/components/toast/toast';
import { ConfirmDialog } from './shared/components/confirm-dialog/confirm-dialog';
import { DemoBadge } from './shared/components/demo-badge/demo-badge';

@Component({
  selector: 'app-root',
  imports: [ReauthDialog, RouterOutlet, ToastComponent, ConfirmDialog, DemoBadge],
  templateUrl: './app.html',
  styleUrl: './app.css',
})
export class App {}
