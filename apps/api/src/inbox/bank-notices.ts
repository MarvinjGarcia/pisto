/**
 * Intérpretes de los avisos que los bancos mandan por correo. Cada uno lee el
 * texto plano de un remitente conocido y devuelve un movimiento sugerido o la
 * razón por la que el correo no es un movimiento (inicio de sesión, cambio de
 * contraseña, compra rechazada, promociones...).
 *
 * Las horas de los avisos son de Honduras (UTC−6, sin horario de verano).
 */

export type NoticeProvider =
  'bac' | 'promerica' | 'ficohsa' | 'atlantida' | 'kash';
export type NoticeKind = 'expense' | 'income' | 'transfer';

export interface BankEmail {
  from: string;
  subject: string;
  /** Cuándo llegó el correo (ISO 8601): respaldo cuando el aviso no trae fecha. */
  receivedAt: string;
  text: string;
}

export interface BankNotice {
  provider: NoticeProvider;
  kind: NoticeKind;
  amountMinor: string;
  currency: 'HNL' | 'USD';
  occurredAt: string;
  /** Comercio o concepto: «DUNKIN DONUTS MALL», «Planilla · Segunda quincena». */
  description: string;
  /** Últimos 4 dígitos de la tarjeta o cuenta de donde salió (o a la que entró). */
  instrument: string | null;
  /** Últimos 4 dígitos (o nombre) del destino de una transferencia. */
  counterpart: string | null;
  reference: string | null;
}

export type NoticeResult = { notice: BankNotice } | { ignored: string };

const TZ = '-06:00';

interface Parser {
  provider: NoticeProvider;
  senders: string[];
  parse(email: BankEmail, lines: string[]): BankNotice | string;
}

/** Remitentes que el script de Gmail debe reenviar. */
export const NOTICE_SENDERS = () => parsers.flatMap((p) => p.senders);

export function parseBankEmail(email: BankEmail): NoticeResult {
  const sender = senderAddress(email.from);
  const parser = parsers.find((p) => p.senders.includes(sender));
  if (!parser) return { ignored: 'unknown-sender' };
  const text = repairText(email.text);
  const lines = text
    .split(/\r?\n/)
    .map((line) =>
      line
        .replace(/[|*\t ]/g, ' ')
        .replace(/\s+/g, ' ')
        .trim(),
    )
    .filter((line) => line && !/^\[[^\]]*\]$/.test(line) && !/^-+$/.test(line));
  try {
    const result = parser.parse({ ...email, text }, lines);
    return typeof result === 'string'
      ? { ignored: result }
      : { notice: result };
  } catch {
    return { ignored: 'unreadable' };
  }
}

export function senderAddress(from: string) {
  const match = /<([^>]+)>/.exec(from);
  return (match ? match[1] : from).trim().toLowerCase();
}

/**
 * Algunos avisos llegan con las tildes rotas («AtlÃ¡ntida», «JOSU�»): se
 * recuperan cuando el texto se leyó como latin-1 y se quitan los irreparables.
 */
export function repairText(text: string) {
  return text
    .replace(/[Â-ô][\u0080-¿]{1,3}/g, (run) => {
      const decoded = Buffer.from(run, 'latin1').toString('utf8');
      return decoded.includes('�') ? run : decoded;
    })
    .replace(/�/g, '');
}

/** «L 1,250.50», «LPS800.00», «HNL 3,800.00», «$12», «USD 9.99», «L3500». */
export function parseMoney(
  value: string,
  fallbackCurrency: 'HNL' | 'USD' = 'HNL',
): { amountMinor: string; currency: 'HNL' | 'USD' } | null {
  const match =
    /(hnl|lempiras?|l(?:ps)?\.?|usd|us\$|\$|d[oó]lares?)?\s*(\d{1,3}(?:,\d{3})+(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?)/i.exec(
      value,
    );
  if (!match) return null;
  const prefix = (match[1] ?? '').toLowerCase();
  const currency = /usd|\$|d[oó]lar/.test(prefix)
    ? 'USD'
    : prefix
      ? 'HNL'
      : fallbackCurrency;
  const [whole, cents = ''] = match[2].replace(/,/g, '').split('.');
  const minor = BigInt(whole) * 100n + BigInt(cents.padEnd(2, '0') || '0');
  if (minor <= 0n) return null;
  return { amountMinor: minor.toString(), currency };
}

/** Una fecha y hora locales de Honduras como instante ISO. */
export function localInstant(
  year: number,
  month: number,
  day: number,
  hour = 12,
  minute = 0,
  second = 0,
): string | null {
  if (year < 100) year += 2000; // Ficohsa escribe «0026».
  const check = new Date(Date.UTC(year, month - 1, day));
  if (
    month < 1 ||
    month > 12 ||
    check.getUTCMonth() !== month - 1 ||
    hour > 23 ||
    minute > 59 ||
    second > 59
  )
    return null;
  const pad = (n: number, size = 2) => String(n).padStart(size, '0');
  return new Date(
    `${pad(year, 4)}-${pad(month)}-${pad(day)}T${pad(hour)}:${pad(minute)}:${pad(second)}${TZ}`,
  ).toISOString();
}

/** «08:53 pm», «12:07:02», «10:32:03». */
function parseTime(value: string | undefined) {
  const match = /(\d{1,2}):(\d{2})(?::(\d{2}))?\s*([ap])?\.?\s*m?\.?/i.exec(
    value ?? '',
  );
  if (!match) return null;
  let hour = Number(match[1]);
  const meridian = match[4]?.toLowerCase();
  if (meridian === 'p' && hour < 12) hour += 12;
  if (meridian === 'a' && hour === 12) hour = 0;
  return { hour, minute: Number(match[2]), second: Number(match[3] ?? 0) };
}

/** La línea que sigue a una etiqueta («Monto» → «L 405»). */
function after(lines: string[], label: RegExp, skip = 1) {
  const index = lines.findIndex((line) => label.test(line));
  return index < 0 ? undefined : lines[index + skip];
}

/** El valor de «Etiqueta: valor» en la misma línea. */
function field(lines: string[], label: RegExp) {
  for (const line of lines) {
    const match = new RegExp(`^${label.source}\\s*:\\s*(.*)$`, 'i').exec(line);
    if (match) return match[1].trim();
  }
  return undefined;
}

const last4 = (value: string | undefined) =>
  /(\d{4})\D*$/.exec(value ?? '')?.[1] ?? null;

const tidy = (value: string | undefined) =>
  (value ?? '').replace(/\s+/g, ' ').trim();

function receivedFallback(email: BankEmail) {
  const date = new Date(email.receivedAt);
  return Number.isNaN(date.getTime()) ? null : date.toISOString();
}

const parsers: Parser[] = [
  {
    // BAC Credomatic: compras con tarjeta.
    provider: 'bac',
    senders: ['notificacion_hn@baccredomatic.com'],
    parse(email, lines) {
      const comercio = lines.findIndex((line) => /^comercio$/i.test(line));
      if (comercio < 0) return 'not-a-movement';
      const labeled = /^monto$/i.test(lines[comercio + 1] ?? '');
      const merchant = lines[comercio + (labeled ? 2 : 1)];
      const money = parseMoney(lines[comercio + (labeled ? 3 : 2)] ?? '');
      if (!merchant || !money) return 'unreadable';
      const estadoIndex = lines.findIndex((line) => /^estado$/i.test(line));
      if (estadoIndex >= 0) {
        // «Tipo de compra / Estado / Tarjeta Presente / Aprobada».
        const tipoFirst = /^tipo de compra$/i.test(
          lines[estadoIndex - 1] ?? '',
        );
        const status = lines[estadoIndex + (tipoFirst ? 2 : 1)] ?? '';
        if (!/aprobad/i.test(status)) return 'declined';
      }
      const when = /(\d{4})\/(\d{2})\/(\d{2})\D+(\d{2}):(\d{2}):?(\d{2})?/.exec(
        after(lines, /^horario$/i) ?? '',
      );
      const occurredAt = when
        ? localInstant(
            +when[1],
            +when[2],
            +when[3],
            +when[4],
            +when[5],
            +(when[6] ?? 0),
          )
        : receivedFallback(email);
      if (!occurredAt) return 'unreadable';
      const card =
        /(?:visa|mastercard|master|amex|american express)\s*\D{0,6}(\d{4})/i.exec(
          email.text,
        );
      return {
        provider: 'bac',
        kind: 'expense',
        ...money,
        occurredAt,
        description: titleCase(tidy(merchant)),
        instrument: card?.[1] ?? null,
        counterpart: null,
        reference: null,
      };
    },
  },
  {
    // Promerica: compras con tarjeta («Notificacion de alertas»).
    provider: 'promerica',
    senders: ['alertascompras@infobancopromerica.com'],
    parse(email, lines) {
      if (!/consumo/i.test(email.text)) return 'not-a-movement';
      const merchant = field(lines, /comercio/);
      const currencyName = field(lines, /moneda/) ?? '';
      const money = parseMoney(
        field(lines, /monto/) ?? '',
        /d[oó]lar|usd/i.test(currencyName) ? 'USD' : 'HNL',
      );
      if (!merchant || !money) return 'unreadable';
      // Promerica escribe mes/día/año: «11/25/2026 12:04:22».
      const when =
        /(\d{1,2})\/(\d{1,2})\/(\d{4})\s+(\d{1,2}):(\d{2}):?(\d{2})?/.exec(
          field(lines, /fecha y hora/) ?? '',
        );
      const occurredAt = when
        ? localInstant(
            +when[3],
            +when[1],
            +when[2],
            +when[4],
            +when[5],
            +(when[6] ?? 0),
          )
        : receivedFallback(email);
      if (!occurredAt) return 'unreadable';
      return {
        provider: 'promerica',
        kind: 'expense',
        ...money,
        occurredAt,
        description: titleCase(tidy(merchant)),
        instrument: last4(field(lines, /n[uú]mero de tarjeta/)),
        counterpart: null,
        reference: null,
      };
    },
  },
  {
    // Promerica: transferencias recibidas (la planilla).
    provider: 'promerica',
    senders: ['notificaciones@bancopromerica.com'],
    parse(email) {
      const text = email.text.replace(/[*\s]+/g, ' ');
      const match =
        /la empresa (.+?) te ha realizado una transferencia(?: por concepto de (.+?))? por la cantidad de ([A-Za-z$.]*\s?[\d,]+(?:\.\d{1,2})?)/i.exec(
          text,
        );
      if (!match) return 'not-a-movement';
      const money = parseMoney(match[3]);
      const occurredAt = receivedFallback(email);
      if (!money || !occurredAt) return 'unreadable';
      const concept = tidy(match[2]);
      return {
        provider: 'promerica',
        kind: 'income',
        ...money,
        occurredAt,
        description: titleCase(
          concept ? `${tidy(match[1])} · ${concept}` : tidy(match[1]),
        ),
        instrument: null,
        counterpart: null,
        reference: null,
      };
    },
  },
  {
    // Ficohsa: compras con tarjeta de débito.
    provider: 'ficohsa',
    senders: ['notificaciones_ficohsa@ficohsa2.hn'],
    parse(email, lines) {
      if (!/compra con tu tarjeta/i.test(email.text)) return 'not-a-movement';
      const money = parseMoney(after(lines, /^monto$/i) ?? '');
      const merchant = after(lines, /^comercio$/i);
      if (!money || !merchant) return 'unreadable';
      const day = /(\d{1,2})\/(\d{1,2})\/(\d{2,4})/.exec(
        after(lines, /^d[ií]a$/i) ?? '',
      );
      const received = receivedFallback(email);
      let occurredAt = day ? localInstant(+day[3], +day[2], +day[1]) : received;
      // El aviso solo trae el día: si llegó ese mismo día, vale la hora de llegada.
      if (
        occurredAt &&
        received &&
        occurredAt.slice(0, 10) === hondurasDay(received)
      )
        occurredAt = received;
      if (!occurredAt) return 'unreadable';
      return {
        provider: 'ficohsa',
        kind: 'expense',
        ...money,
        occurredAt,
        description: titleCase(tidy(merchant)),
        instrument: last4(
          /tarjeta de d[eé]bito\s*\**\s*(\d{4})/i.exec(email.text)?.[1],
        ),
        counterpart: null,
        reference: null,
      };
    },
  },
  {
    // Ficohsa banca en línea: transferencias ACH y a terceros.
    provider: 'ficohsa',
    senders: ['interbanca@ficohsa.com'],
    parse(email, lines) {
      if (!/aviso de transferencia/i.test(email.text)) return 'not-a-movement';
      const status = field(lines, /estado/) ?? '';
      if (status && !/procesad|exitos|aplicad/i.test(status)) return 'declined';
      const split = lines.findIndex((line) => /^cuenta destino$/i.test(line));
      const origin = split < 0 ? lines : lines.slice(0, split);
      const destination = split < 0 ? [] : lines.slice(split);
      const money = parseMoney(field(lines, /monto/) ?? '');
      if (!money) return 'unreadable';
      const day = /(\d{1,2})\/(\d{1,2})\/(\d{2,4})/.exec(
        field(lines, /fecha/) ?? '',
      );
      const received = receivedFallback(email);
      let occurredAt = day ? localInstant(+day[3], +day[2], +day[1]) : received;
      if (
        occurredAt &&
        received &&
        occurredAt.slice(0, 10) === hondurasDay(received)
      )
        occurredAt = received;
      if (!occurredAt) return 'unreadable';
      const owner = normalizeName(field(origin, /titular/));
      const payee = field(destination, /titular/) ?? '';
      const own = owner !== '' && normalizeName(payee) === owner;
      const concept = tidy(field(lines, /concepto/));
      return {
        provider: 'ficohsa',
        kind: own ? 'transfer' : 'expense',
        ...money,
        occurredAt,
        description: own
          ? concept || 'Transferencia'
          : [`Transferencia a ${titleCase(payee)}`, concept]
              .filter(Boolean)
              .join(' · '),
        instrument: last4(field(origin, /n[uú]mero de cuenta/)),
        counterpart: last4(field(destination, /n[uú]mero de cuenta/)),
        reference: field(lines, /referencia/) || null,
      };
    },
  },
  {
    // Banco Atlántida: compras con tarjeta y transacciones de la cuenta.
    provider: 'atlantida',
    senders: ['noreply@bancatlan.hn', 'no-contestar@bancatlan.hn'],
    parse(email, lines) {
      if (
        !/se ha registrado una transacci[oó]n|se realiz[oó] un pago/i.test(
          email.text,
        )
      )
        return 'not-a-movement';
      const labels =
        /^(n[uú]mero de tarjeta|nombre de comercio|monto( de compra)?|hora|fecha|transacci[oó]n|cuenta destino|descripci[oó]n|si no reconoces.*)$/i;
      const value = (label: RegExp) => {
        const index = lines.findIndex((line) => label.test(line));
        const next = index < 0 ? undefined : lines[index + 1];
        return next && !labels.test(next) ? next : undefined;
      };
      const money = parseMoney(value(/^monto( de compra)?$/i) ?? '');
      if (!money) return 'unreadable';
      const day = /(\d{1,2})\/(\d{1,2})\/(\d{4})/.exec(value(/^fecha$/i) ?? '');
      const time = parseTime(value(/^hora$/i));
      const occurredAt = day
        ? localInstant(
            +day[3],
            +day[2],
            +day[1],
            time?.hour ?? 12,
            time?.minute ?? 0,
            time?.second ?? 0,
          )
        : receivedFallback(email);
      if (!occurredAt) return 'unreadable';
      const merchant = value(/^nombre de comercio$/i);
      if (merchant)
        return {
          provider: 'atlantida',
          kind: 'expense',
          ...money,
          occurredAt,
          description: titleCase(tidy(merchant)),
          instrument: last4(value(/^n[uú]mero de tarjeta$/i)),
          counterpart: null,
          reference: null,
        };
      const operation = tidy(value(/^transacci[oó]n$/i)) || 'Transacción';
      const note = tidy(value(/^descripci[oó]n$/i));
      const account = /cuenta no\.?\s*([X\d]+)/i.exec(email.text)?.[1];
      const counterpart = last4(value(/^cuenta destino$/i));
      return {
        provider: 'atlantida',
        kind: 'expense',
        ...money,
        occurredAt,
        description: [
          counterpart ? `${operation} ••${counterpart}` : operation,
          note,
        ]
          .filter(Boolean)
          .join(' · '),
        instrument: last4(account),
        counterpart,
        reference: null,
      };
    },
  },
  {
    // Kash: transferencias enviadas.
    provider: 'kash',
    senders: ['no-reply@kashlatam.com'],
    parse(email, lines) {
      if (!/transferencia realizada/i.test(email.text)) return 'not-a-movement';
      const money = parseMoney(after(lines, /^monto transferido$/i) ?? '');
      if (!money) return 'unreadable';
      const dateIndex = lines.findIndex((line) => /^fecha y hora$/i.test(line));
      const day = /(\d{1,2})\/(\d{1,2})\/(\d{4})/.exec(
        lines[dateIndex + 1] ?? '',
      );
      const time = parseTime(lines[dateIndex + 2]);
      const occurredAt = day
        ? localInstant(
            +day[3],
            +day[2],
            +day[1],
            time?.hour ?? 12,
            time?.minute ?? 0,
          )
        : receivedFallback(email);
      if (!occurredAt) return 'unreadable';
      const recipient = tidy(after(lines, /^destinatario$/i));
      const greeting =
        /transferencia realizada,\s*([^!\s]+)/i.exec(email.text)?.[1] ?? '';
      const own =
        greeting !== '' &&
        normalizeName(recipient).split(' ')[0] === normalizeName(greeting);
      const payment = lines.findIndex((line) =>
        /^m[eé]todo de pago$/i.test(line),
      );
      const concept = tidy(after(lines, /^concepto$/i));
      return {
        provider: 'kash',
        kind: own ? 'transfer' : 'expense',
        ...money,
        occurredAt,
        description: [
          own ? 'Kash' : `Kash a ${titleCase(recipient)}`,
          concept && !/^m[eé]todo de pago$/i.test(concept) ? concept : '',
        ]
          .filter(Boolean)
          .join(' · '),
        instrument: last4(lines[payment + 1]),
        counterpart: null,
        reference:
          /n[°º]?\s*de referencia:\s*(\S+)/i.exec(email.text)?.[1] ?? null,
      };
    },
  },
];

function hondurasDay(iso: string) {
  return new Date(new Date(iso).getTime() - 6 * 3600_000)
    .toISOString()
    .slice(0, 10);
}

function normalizeName(value: string | undefined) {
  return (value ?? '')
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase()
    .replace(/\s+/g, ' ')
    .trim();
}

function titleCase(value: string) {
  return value
    .toLowerCase()
    .replace(
      /(^|[\s·])(\p{L})/gu,
      (_, space: string, letter: string) => space + letter.toUpperCase(),
    );
}
