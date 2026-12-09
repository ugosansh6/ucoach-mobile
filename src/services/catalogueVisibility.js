// Old environments retain the catalogue they had before the V2.3 schema.
// Permission, network, and server failures must not widen a catalogue.
export async function readCatalogueSurface(view, legacy, read, visibilityColumn) {
  try {
    return await read(view, true);
  } catch (error) {
    if (!['PGRST205', '42P01'].includes(error?.code)) throw error;
  }
  if (visibilityColumn) {
    try {
      return await read(legacy, true, visibilityColumn);
    } catch (error) {
      if (!isMissingCatalogueColumn(error)) throw error;
    }
  }
  return read(legacy, false);
}

export function isMissingCatalogueColumn(error) {
  return ['42703', 'PGRST204'].includes(error?.code);
}

export function isMissingCatalogueRpc(error) {
  return ['PGRST202', '42883'].includes(error?.code);
}
