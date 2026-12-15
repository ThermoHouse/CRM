-- 61: Separate waterproofing bucket stock by color. Run after 47; legacy movements remain unclassified.

alter table public.impermeabilizante_movimientos
  add column if not exists inventario_inicial_blanco numeric(12,2),
  add column if not exists entrada_blanco numeric(12,2),
  add column if not exists salida_blanco numeric(12,2),
  add column if not exists inventario_final_blanco numeric(12,2),
  add column if not exists inventario_inicial_rojo numeric(12,2),
  add column if not exists entrada_rojo numeric(12,2),
  add column if not exists salida_rojo numeric(12,2),
  add column if not exists inventario_final_rojo numeric(12,2);

do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'impermeabilizante_stock_blanco_nonnegative' and conrelid = 'public.impermeabilizante_movimientos'::regclass) then
    alter table public.impermeabilizante_movimientos
      add constraint impermeabilizante_stock_blanco_nonnegative check (
        (inventario_inicial_blanco is null or inventario_inicial_blanco >= 0) and
        (entrada_blanco is null or entrada_blanco >= 0) and
        (salida_blanco is null or salida_blanco >= 0) and
        (inventario_final_blanco is null or inventario_final_blanco >= 0)
      );
  end if;
  if not exists (select 1 from pg_constraint where conname = 'impermeabilizante_stock_rojo_nonnegative' and conrelid = 'public.impermeabilizante_movimientos'::regclass) then
    alter table public.impermeabilizante_movimientos
      add constraint impermeabilizante_stock_rojo_nonnegative check (
        (inventario_inicial_rojo is null or inventario_inicial_rojo >= 0) and
        (entrada_rojo is null or entrada_rojo >= 0) and
        (salida_rojo is null or salida_rojo >= 0) and
        (inventario_final_rojo is null or inventario_final_rojo >= 0)
      );
  end if;
end;
$$;
