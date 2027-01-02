import { Routes } from '@angular/router';
import { CatalogPage } from '../catalog';
import { BranchEditor } from './branch-editor';
import { BRANCH_EDITOR } from './branch-token';

// Solo la ruta de sucursales descarga su formulario. Los otros catálogos no lo incluyen.
export const BRANCH_ROUTES: Routes = [
  {
    path: '',
    component: CatalogPage,
    providers: [{ provide: BRANCH_EDITOR, useValue: BranchEditor }],
  },
];
