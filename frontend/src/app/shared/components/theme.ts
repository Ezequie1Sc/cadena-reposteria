import {Component,signal} from '@angular/core';
import {LucideDynamicIcon,LucideSun,LucideMoon} from '@lucide/angular';
export function applyTheme(){
 try{document.documentElement.dataset['theme']=localStorage.getItem('dg-theme')==='dark'?'dark':'light';}catch{/* Preferencia opcional */}
}
@Component({selector:'dg-theme',imports:[LucideDynamicIcon],template:`<button type="button" class="shell-icon-button" [attr.aria-label]="dark()?'Activar modo claro':'Activar modo oscuro'" (click)="toggle()"><svg [lucideIcon]="dark()?sun:moon" [size]="17" aria-hidden="true"></svg></button>`})
export class ThemeToggle{
 readonly sun=LucideSun;readonly moon=LucideMoon;
 dark=signal(document.documentElement.dataset['theme']==='dark');
 toggle(){const next=!this.dark();this.dark.set(next);document.documentElement.dataset['theme']=next?'dark':'light';try{localStorage.setItem('dg-theme',next?'dark':'light');}catch{/* Disponible durante esta sesión */}}
}
