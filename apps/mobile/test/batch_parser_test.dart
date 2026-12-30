import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/movements/batch/batch_parser.dart';
import 'package:money_manager/features/movements/batch/category_guess.dart';
import 'package:money_manager/features/movements/movement_repository.dart';

void main() {
  // Domingo 13 de diciembre de 2026.
  final now = DateTime(2026, 12, 13, 18, 30);
  BigInt l(num value) => BigInt.from((value * 100).round());

  group('parseBatch', () {
    test('amount, note and date in any order', () {
      final lines = parseBatch('''
150 almuerzo
800 gasolina ayer
lunes 300 súper
+12000 sueldo 15/11
L 1,250.50 renta
uber 85.5
2 mil ropa
1.5k zapatos
''', now: now).lines;
      expect(lines.map((e) => e.amountMinor), [
        l(150),
        l(800),
        l(300),
        l(12000),
        l(1250.50),
        l(85.50),
        l(2000),
        l(1500),
      ]);
      expect(lines.map((e) => e.note), [
        'Almuerzo',
        'Gasolina',
        'Súper',
        'Sueldo',
        'Renta',
        'Uber',
        'Ropa',
        'Zapatos',
      ]);
      expect(lines.map((e) => e.income), [
        false,
        false,
        false,
        true,
        false,
        false,
        false,
        false,
      ]);
      expect(lines[0].day, DateTime(2026, 12, 13));
      expect(lines[1].day, DateTime(2026, 12, 12));
      expect(lines[2].day, DateTime(2026, 12, 7)); // el lunes pasado
      expect(lines[3].day, DateTime(2026, 11, 15));
      expect(lines[0].dated, isFalse);
      expect(lines[1].dated, isTrue);
    });

    test('a line with only a date heads the lines below it', () {
      final lines = parseBatch('''
viernes
200 cena
50 café
12 dic
90 farmacia
antier 40 pan
''', now: now).lines;
      expect(lines, hasLength(4));
      expect(lines[0].day, DateTime(2026, 12, 11));
      expect(lines[1].day, DateTime(2026, 12, 11));
      expect(lines[2].day, DateTime(2026, 12, 12));
      expect(lines[3].day, DateTime(2026, 12, 11));
    });

    test('dates without a year never fall in the future', () {
      final lines = parseBatch('100 regalo 24/12\n50 x 15 de enero', now: now);
      expect(lines.lines[0].day, DateTime(2025, 12, 24));
      expect(lines.lines[1].day, DateTime(2026, 1, 15));
      expect(lines.lines[1].note, 'X');
    });

    test('lines without an amount are kept as not understood', () {
      final parse = parseBatch('almuerzo\n\n150 cena\n31/02 20 algo', now: now);
      expect(parse.understood.map((e) => e.note), ['Cena', '31/02 algo']);
      expect(parse.unclear.single.source, 'almuerzo');
      expect(parse.unclear.single.line, 0);
      expect(parse.understood.first.line, 2);
    });

    test('«mar» is the sea unless it stands alone', () {
      final lines = parseBatch('mar\n300 viaje al mar', now: now).lines;
      expect(lines.single.note, 'Viaje al mar');
      expect(lines.single.day, DateTime(2026, 12, 8)); // martes
    });

    test('a comma with one or two digits is a decimal', () {
      final lines = parseBatch('12,5 chicle\n1,000 renta', now: now).lines;
      expect(lines[0].amountMinor, l(12.50));
      expect(lines[1].amountMinor, l(1000));
    });
  });

  group('CategoryGuess', () {
    const food = Category(
      id: 'food',
      name: 'Comida',
      kind: 'expense',
      color: null,
      icon: 'utensils',
      archived: false,
    );
    const transport = Category(
      id: 'transport',
      name: 'Transporte',
      kind: 'expense',
      color: null,
      icon: 'bus',
      archived: false,
    );
    const fuel = Category(
      id: 'fuel',
      name: 'Gasolina',
      kind: 'expense',
      color: null,
      icon: 'fuel',
      archived: false,
    );
    const salary = Category(
      id: 'salary',
      name: 'Salario',
      kind: 'income',
      color: null,
      icon: 'briefcase-business',
      archived: false,
    );
    Movement past(String note, String category, {String kind = 'expense'}) =>
        Movement({
          'id': note,
          'kind': kind,
          'note': note,
          'category_id': category,
          'occurred_at': '2026-12-01T12:00:00Z',
          'entries': <Map<String, dynamic>>[],
        });

    test('history first, then the first word, the name and the theme', () {
      final guess = CategoryGuess(
        categories: const [food, transport, fuel, salary],
        history: [
          past('Uber aeropuerto', 'transport'),
          past('Uber aeropuerto', 'transport'),
          past('Pulpería', 'food'),
        ],
      );
      expect(guess.guess('uber aeropuerto', kind: 'expense'), 'transport');
      expect(guess.guess('Uber al centro', kind: 'expense'), 'transport');
      expect(guess.guess('Pulpería', kind: 'expense'), 'food');
      expect(guess.guess('gasolina', kind: 'expense'), 'fuel');
      expect(guess.guess('Almuerzo', kind: 'expense'), 'food');
      expect(guess.guess('sueldo', kind: 'income'), 'salary');
      expect(guess.guess('cosa rara', kind: 'expense'), isNull);
      // Sin el mismo icono, una del mismo grupo: taxi → Transporte (bus).
      expect(guess.guess('taxi al centro', kind: 'expense'), 'transport');
      expect(guess.guess('', kind: 'expense'), isNull);
    });

    test('one kind of fast food stands for another before other food', () {
      Category of(String id, String name, String icon) => Category(
        id: id,
        name: name,
        kind: 'expense',
        color: null,
        icon: icon,
        archived: false,
      );
      // Aunque «Comida» se use más: el pollo y la hamburguesa van con la
      // pizza; el helado, con el pastel.
      final guess = CategoryGuess(
        categories: [
          food,
          of('fast', 'Antojos', 'pizza'),
          of('sweets', 'Gustos', 'cake'),
        ],
        history: [past('Sopa', 'food')],
      );
      for (final note in ['KFC', 'Burger King', "Wendy's", 'Subway', 'Pizza']) {
        expect(guess.guess(note, kind: 'expense'), 'fast', reason: note);
      }
      for (final note in ['Helado', 'Donas']) {
        expect(guess.guess(note, kind: 'expense'), 'sweets', reason: note);
      }
      expect(guess.guess('almuerzo', kind: 'expense'), 'food');
    });

    test('learns from what is chosen in the batch', () {
      final guess = CategoryGuess(categories: const [food, transport]);
      expect(guess.guess('Don Pancho', kind: 'expense'), isNull);
      guess.learn('expense', 'Don Pancho', 'food');
      expect(guess.guess('don pancho', kind: 'expense'), 'food');
    });
  });
}
