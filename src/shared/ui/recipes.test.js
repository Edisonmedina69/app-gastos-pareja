import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { receta } from './recipes.js';

test('las recetas declarativas resuelven variantes semánticas y defaults sin mutarlos',()=>{
 const estilo=receta({base:'control',variants:{tono:{suave:'secundario',fuerte:'principal'}},defaultVariants:{tono:'suave'}});
 assert.equal(estilo(),'control secundario');
 assert.equal(estilo({tono:'fuerte',className:'ancho'}),'control principal ancho');
 assert.equal(estilo(),'control secundario');
});
test('los controles comparten tokens del tema y los montos respetan la preferencia de movimiento',()=>{
 const css=readFileSync(new URL('./Controles.module.css',import.meta.url),'utf8');
 const monto=readFileSync(new URL('./Monto.jsx',import.meta.url),'utf8');
 assert.match(css,/background:var\(--accent\)/);
 assert.match(css,/var\(--radius-base\)/);
 assert.match(css,/var\(--density\)|var\(--space\)/);
 assert.match(monto,/animated=\{!reducido\}/);
 assert.match(monto,/NumberFlow/);
});
