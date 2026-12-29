/// Moneda ISO 4217 con su nombre en español.
class CurrencyInfo {
  const CurrencyInfo(this.code, this.name);
  final String code, name;
}

/// Las monedas que se ofrecen al elegir una. La API acepta cualquier código de
/// tres letras mayúsculas; esta lista solo evita tener que escribirlo.
const currencyCatalog = <CurrencyInfo>[
  CurrencyInfo('HNL', 'Lempira hondureño'),
  CurrencyInfo('USD', 'Dólar estadounidense'),
  CurrencyInfo('EUR', 'Euro'),
  CurrencyInfo('GTQ', 'Quetzal guatemalteco'),
  CurrencyInfo('NIO', 'Córdoba nicaragüense'),
  CurrencyInfo('CRC', 'Colón costarricense'),
  CurrencyInfo('PAB', 'Balboa panameño'),
  CurrencyInfo('BZD', 'Dólar beliceño'),
  CurrencyInfo('MXN', 'Peso mexicano'),
  CurrencyInfo('COP', 'Peso colombiano'),
  CurrencyInfo('VES', 'Bolívar venezolano'),
  CurrencyInfo('PEN', 'Sol peruano'),
  CurrencyInfo('BOB', 'Boliviano'),
  CurrencyInfo('CLP', 'Peso chileno'),
  CurrencyInfo('ARS', 'Peso argentino'),
  CurrencyInfo('UYU', 'Peso uruguayo'),
  CurrencyInfo('PYG', 'Guaraní paraguayo'),
  CurrencyInfo('BRL', 'Real brasileño'),
  CurrencyInfo('DOP', 'Peso dominicano'),
  CurrencyInfo('CUP', 'Peso cubano'),
  CurrencyInfo('HTG', 'Gourde haitiano'),
  CurrencyInfo('JMD', 'Dólar jamaiquino'),
  CurrencyInfo('TTD', 'Dólar de Trinidad y Tobago'),
  CurrencyInfo('CAD', 'Dólar canadiense'),
  CurrencyInfo('GBP', 'Libra esterlina'),
  CurrencyInfo('CHF', 'Franco suizo'),
  CurrencyInfo('SEK', 'Corona sueca'),
  CurrencyInfo('NOK', 'Corona noruega'),
  CurrencyInfo('DKK', 'Corona danesa'),
  CurrencyInfo('PLN', 'Esloti polaco'),
  CurrencyInfo('CZK', 'Corona checa'),
  CurrencyInfo('HUF', 'Forinto húngaro'),
  CurrencyInfo('RON', 'Leu rumano'),
  CurrencyInfo('TRY', 'Lira turca'),
  CurrencyInfo('RUB', 'Rublo ruso'),
  CurrencyInfo('UAH', 'Grivna ucraniana'),
  CurrencyInfo('ILS', 'Nuevo séquel israelí'),
  CurrencyInfo('AED', 'Dírham de los Emiratos'),
  CurrencyInfo('SAR', 'Riyal saudí'),
  CurrencyInfo('EGP', 'Libra egipcia'),
  CurrencyInfo('MAD', 'Dírham marroquí'),
  CurrencyInfo('NGN', 'Naira nigeriano'),
  CurrencyInfo('GHS', 'Cedi ghanés'),
  CurrencyInfo('KES', 'Chelín keniano'),
  CurrencyInfo('ZAR', 'Rand sudafricano'),
  CurrencyInfo('INR', 'Rupia india'),
  CurrencyInfo('PKR', 'Rupia pakistaní'),
  CurrencyInfo('BDT', 'Taka bangladesí'),
  CurrencyInfo('CNY', 'Yuan chino'),
  CurrencyInfo('HKD', 'Dólar hongkonés'),
  CurrencyInfo('TWD', 'Nuevo dólar taiwanés'),
  CurrencyInfo('JPY', 'Yen japonés'),
  CurrencyInfo('KRW', 'Won surcoreano'),
  CurrencyInfo('THB', 'Baht tailandés'),
  CurrencyInfo('VND', 'Dong vietnamita'),
  CurrencyInfo('IDR', 'Rupia indonesia'),
  CurrencyInfo('MYR', 'Ringgit malayo'),
  CurrencyInfo('SGD', 'Dólar singapurense'),
  CurrencyInfo('PHP', 'Peso filipino'),
  CurrencyInfo('AUD', 'Dólar australiano'),
  CurrencyInfo('NZD', 'Dólar neozelandés'),
];

/// Las que el servidor acepta hoy en una cuenta (`accounts.dto.ts`). Ofrecer otra
/// solo llevaría a un error al guardar.
const accountCurrencies = ['HNL', 'USD', 'EUR'];

/// Nombre de una moneda si está en el catálogo; si no, su código.
String currencyName(String code) {
  for (final currency in currencyCatalog) {
    if (currency.code == code) return currency.name;
  }
  return code;
}
