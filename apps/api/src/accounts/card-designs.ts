// Fondos de tarjeta que acepta la base de datos (CHECK de public.accounts y
// private.set_account_card_design). Añadir uno exige una migración.
export const cardDesigns = [
  'plain',
  'gradient',
  'rings',
  'waves',
  'diagonal',
  'dots',
  'grid',
  'topo',
  'stripes',
  'mesh',
  'monogram',
] as const;

export type CardDesign = (typeof cardDesigns)[number];
