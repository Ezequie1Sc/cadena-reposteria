import { InjectionToken, Type } from '@angular/core';
import type { BranchEditor } from './branch-editor';

export const BRANCH_EDITOR = new InjectionToken<Type<BranchEditor>>('Formulario de sucursal');
