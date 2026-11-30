/** Interactúa con el combobox por su superficie visible, también en pruebas heredadas. */
export async function seleccionar(control, valor) {
  const etiqueta = await control.locator('option').evaluateAll((ops, v) => ops.find(o => o.value === v)?.textContent, valor);
  if (etiqueta == null) throw new Error(`Opción no encontrada: ${valor}`);
  await control.click();
  await control.getByRole('option', {name:etiqueta,exact:true}).click();
}
export async function valorControl(control) {
  return control.evaluate(el => el.matches('input,textarea,select') ? el.value : el.querySelector('select')?.value);
}
