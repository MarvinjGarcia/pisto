import { readFileSync } from 'node:fs';
import {
  NOTICE_SENDERS,
  parseBankEmail,
  parseMoney,
  repairText,
  type BankEmail,
} from './bank-notices.js';

// Avisos sintéticos con la forma exacta de los reales: nombres, tarjetas y
// referencias inventados.
const email = (
  from: string,
  text: string,
  receivedAt = '2026-12-13T16:32:09Z',
): BankEmail => ({
  from,
  subject: 'Aviso',
  receivedAt,
  text,
});
const notice = (input: BankEmail) => {
  const result = parseBankEmail(input);
  if (!('notice' in result)) throw new Error(`ignored: ${result.ignored}`);
  return result.notice;
};
const ignored = (input: BankEmail) => {
  const result = parseBankEmail(input);
  return 'ignored' in result ? result.ignored : 'parsed';
};

const bac = (status = 'Aprobada') => ` Logo BAC Credomatic\t
 \t
BAC Credomatic Informa:

VISA 1234

Estimado cliente, notificamos que se ha realizado la siguiente
transacción con su tarjeta. A continuación el detalle de la misma.

Detalles del movimiento:

 \t \t
Comercio

Monto

CAFE DEL PARQUE MALL

L 1,405.50

 \t
Horario

2026/12/13-10:32:03

 \t \t
Tipo de compra

Estado

Tarjeta Presente

${status}

 \tPara consultas o dudas sobre esta transacción, escríbenos a
WhatsApp al (504) 0000-0000.`;

describe('bank notice parsers', () => {
  it('reads a BAC card purchase and skips declined ones', () => {
    expect(
      notice(email('BAC <notificacion_hn@baccredomatic.com>', bac())),
    ).toEqual({
      provider: 'bac',
      kind: 'expense',
      amountMinor: '140550',
      currency: 'HNL',
      occurredAt: '2026-12-13T16:32:03.000Z',
      description: 'Cafe Del Parque Mall',
      instrument: '1234',
      counterpart: null,
      reference: null,
    });
    expect(
      ignored(email('notificacion_hn@baccredomatic.com', bac('Rechazada'))),
    ).toBe('declined');
  });

  it('reads a Promerica purchase with month-first dates', () => {
    const text = `Banco Promerica le informa que usted ha realizado el siguiente consumo:

Numero de tarjeta: 4040-XXXX-XXXX-5678
Marca: CUENTA DE AHORRO (LEMPIRAS)
Comercio: POLLO FRITO CENTRO TGU
Pais: HONDURAS
Moneda: LEMPIRAS
Monto: 219.00
Fecha y Hora: 11/25/2026 12:04:22

En caso de no reconocer este consumo le invitamos a que nos contacte.`;
    const result = notice(email('alertascompras@infobancopromerica.com', text));
    expect(result).toMatchObject({
      provider: 'promerica',
      kind: 'expense',
      amountMinor: '21900',
      currency: 'HNL',
      occurredAt: '2026-11-25T18:04:22.000Z',
      description: 'Pollo Frito Centro Tgu',
      instrument: '5678',
    });
    const dollars = notice(
      email(
        'alertascompras@infobancopromerica.com',
        text
          .replace('Moneda: LEMPIRAS', 'Moneda: DOLARES')
          .replace('219.00', '9.99'),
      ),
    );
    expect(dollars).toMatchObject({ currency: 'USD', amountMinor: '999' });
  });

  it('reads a Promerica payroll deposit as income on the day it arrived', () => {
    const text = `*Notificación de transacción*

Estimado (a)* PERSONA DE PRUEBA *

Banco Promerica te informa que la empresa *PLANILLA EMPRESA EJEMPLO* te ha realizado una transferencia por concepto de *SEGUNDA QUINCENA DE NOVIEMBRE * por la cantidad de *LPS 15,000.00*

Gracias por tu preferencia.`;
    expect(
      notice(
        email(
          'Notificaciones <notificaciones@bancopromerica.com>',
          text,
          '2026-12-07T20:16:20Z',
        ),
      ),
    ).toMatchObject({
      provider: 'promerica',
      kind: 'income',
      amountMinor: '1500000',
      occurredAt: '2026-12-07T20:16:20.000Z',
      description: 'Planilla Empresa Ejemplo · Segunda Quincena De Noviembre',
    });
    expect(
      ignored(
        email(
          'notificaciones@bancopromerica.com',
          'Se ha iniciado sesión en tu banca.',
        ),
      ),
    ).toBe('not-a-movement');
  });

  it('reads Ficohsa debit purchases with a two-digit year', () => {
    const text = ` Banco Ficohsa

| |
| |
| Te informamos que se ha realizado una compra con tu Tarjeta de Débito****4321 |
| |
| *Monto* |
| HNL 1,265.01 |
| |
| *Comercio* |
| PAGO DE TELEFONIA |
| |
| *Día* |
| 10/11/0026 |
| |
| Ingresa al portal de *Gestiones en Línea* |`;
    // Llegó otro día: vale el mediodía del día del aviso.
    expect(
      notice(
        email(
          'notificaciones_ficohsa@ficohsa2.hn',
          text,
          '2026-11-11T15:00:00Z',
        ),
      ),
    ).toMatchObject({
      provider: 'ficohsa',
      kind: 'expense',
      amountMinor: '126501',
      occurredAt: '2026-11-10T18:00:00.000Z',
      description: 'Pago De Telefonia',
      instrument: '4321',
    });
    // Llegó ese mismo día: vale la hora de llegada.
    expect(
      notice(
        email(
          'notificaciones_ficohsa@ficohsa2.hn',
          text,
          '2026-11-10T23:38:43Z',
        ),
      ).occurredAt,
    ).toBe('2026-11-10T23:38:43.000Z');
  });

  const ficohsaTransfer = (payee: string, status = 'Procesada') => `| |
| Aviso de Transferencia a Terceros |
| |
| Cuenta Origen |
| Titular: | PERSONA DE PRUEBA |
| Número de cuenta: | XXXXXXX1111 |
| Moneda: | HNL |
| Tipo: | Cuenta de ahorros |
| Cuenta Destino |
| Titular: | ${payee} |
| Número de cuenta: | 200000002222 |
| Moneda: | HNL |
| Tipo: | Cuenta de ahorros |
| Datos de la operación |
| Operador: | PERSONA DE PRUEBA |
| Concepto: | Stock |
| Monto: | HNL 1,000.00 |
| Fecha: | 15/11/2026 |
| Resultado |
| Estado: | ${status} |
| Referencia: | FT00000TEST |
| Mensaje: | |`;

  it('reads Ficohsa transfers to others and between own accounts', () => {
    expect(
      notice(
        email(
          'interbanca@ficohsa.com',
          ficohsaTransfer('OTRA PERSONA'),
          '2026-11-15T22:43:19Z',
        ),
      ),
    ).toEqual({
      provider: 'ficohsa',
      kind: 'expense',
      amountMinor: '100000',
      currency: 'HNL',
      occurredAt: '2026-11-15T22:43:19.000Z',
      description: 'Transferencia a Otra Persona · Stock',
      instrument: '1111',
      counterpart: '2222',
      reference: 'FT00000TEST',
    });
    expect(
      notice(
        email('interbanca@ficohsa.com', ficohsaTransfer('Persona de Prueba')),
      ).kind,
    ).toBe('transfer');
    expect(
      ignored(
        email('interbanca@ficohsa.com', ficohsaTransfer('OTRA', 'Rechazada')),
      ),
    ).toBe('declined');
    expect(
      ignored(
        email(
          'interbanca@ficohsa.com',
          '| Modificación de Contraseña |\n| Estimado cliente se ha realizado exitosamente el cambio de su contraseña. |',
        ),
      ),
    ).toBe('not-a-movement');
  });

  it('reads Atlántida card purchases, account transfers and repairs broken accents', () => {
    const card = `[Banco AtlÃ¡ntida]

12 de Dec de 2026

Hola, PERSONA DE PRUEBA

Te informamos que se ha registrado una transacción con tu tarjeta Debito
Pago Plus Instantanea 2
Detalle

Número de tarjeta
9876

Nombre de comercio
HAMBURGUESAS EL PUENTE Tegucigalpa HN
Monto de compra
LPS 294.89
Hora
12:07:02
Fecha
12/12/2026
Si no reconoces esta actividad, comunícate de inmediato.`;
    expect(notice(email('noreply@bancatlan.hn', card))).toMatchObject({
      provider: 'atlantida',
      kind: 'expense',
      amountMinor: '29489',
      occurredAt: '2026-12-12T18:07:02.000Z',
      description: 'Hamburguesas El Puente Tegucigalpa Hn',
      instrument: '9876',
    });
    const account = `[Banco AtlÃ¡ntida]

10 de noviembre de 2026

Hola, PERSONA DE PRUEBA JOSU�

Te informamos que se ha registrado una transacción en tu cuenta No.
XXXXXXXXXX3333.
Detalle

Transacción
Transferencia a Terceros
Cuenta destino
XXXXXXXXXX4444
Monto
LPS800.00
Descripción
[Hora] \t
Hora
08:14 AM
[Fecha] \t
Fecha
10/11/2026
Si no reconoces esta actividad, comunícate de inmediato.`;
    expect(notice(email('noreply@bancatlan.hn', account))).toMatchObject({
      kind: 'expense',
      amountMinor: '80000',
      occurredAt: '2026-11-10T14:14:00.000Z',
      description: 'Transferencia a Terceros ••4444',
      instrument: '3333',
      counterpart: '4444',
    });
    expect(
      ignored(
        email(
          'noreply@bancatlan.hn',
          'Te informamos que hemos detectado un inicio de sesión en tu banca en línea.',
        ),
      ),
    ).toBe('not-a-movement');
    expect(repairText('AtlÃ¡ntida JOSU�')).toBe('Atlántida JOSU');
  });

  const kash = (recipient: string) => `¡Transferencia realizada, Persona!

Monto transferido

L3500

N° de referencia: 5NTEST

Fecha y hora

07/12/2026

08:52 pm

Destinatario

${recipient}

#usuario

Concepto

Método de pago

Tarjeta ****5678

Promerica

Sabías que…

Puedes programar esta transferencia`;

  it('reads Kash transfers to others and to oneself', () => {
    expect(
      notice(email('no-reply@kashlatam.com', kash('Otra Persona'))),
    ).toEqual({
      provider: 'kash',
      kind: 'expense',
      amountMinor: '350000',
      currency: 'HNL',
      occurredAt: '2026-12-08T02:52:00.000Z',
      description: 'Kash a Otra Persona',
      instrument: '5678',
      counterpart: null,
      reference: '5NTEST',
    });
    expect(
      notice(email('no-reply@kashlatam.com', kash('Persona Prueba'))).kind,
    ).toBe('transfer');
    expect(
      ignored(
        email(
          'no-reply@kashlatam.com',
          'Nuevo inicio de sesión en tu cuenta Kash',
        ),
      ),
    ).toBe('not-a-movement');
  });

  it('ignores unknown senders and lists every sender the script must forward', () => {
    expect(ignored(email('promos@baccredomatic.com', bac()))).toBe(
      'unknown-sender',
    );
    expect(NOTICE_SENDERS()).toEqual(
      expect.arrayContaining([
        'notificacion_hn@baccredomatic.com',
        'alertascompras@infobancopromerica.com',
        'notificaciones@bancopromerica.com',
        'notificaciones_ficohsa@ficohsa2.hn',
        'interbanca@ficohsa.com',
        'noreply@bancatlan.hn',
        'no-reply@kashlatam.com',
      ]),
    );
  });

  it('keeps the Gmail script forwarding exactly the senders the API reads', () => {
    const script = readFileSync(
      new URL(
        '../../../../tools/gmail-avisos/avisos-pisto.gs',
        import.meta.url,
      ),
      'utf8',
    );
    const list = /var REMITENTES = \[([^\]]*)\]/.exec(script)?.[1] ?? '';
    const forwarded = [...list.matchAll(/'([^']+)'/g)].map((m) => m[1]);
    expect([...forwarded].sort()).toEqual([...NOTICE_SENDERS()].sort());
  });

  it('parses money in every format the banks use', () => {
    expect(parseMoney('L 405')).toEqual({
      amountMinor: '40500',
      currency: 'HNL',
    });
    expect(parseMoney('LPS800.00')).toEqual({
      amountMinor: '80000',
      currency: 'HNL',
    });
    expect(parseMoney('HNL 3,800.00')).toEqual({
      amountMinor: '380000',
      currency: 'HNL',
    });
    expect(parseMoney('$12.5')).toEqual({
      amountMinor: '1250',
      currency: 'USD',
    });
    expect(parseMoney('L0')).toBeNull();
  });
});
