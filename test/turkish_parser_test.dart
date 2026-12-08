import 'package:flutter_test/flutter_test.dart';
import 'package:sesli_defter/models/ledger_entry.dart';
import 'package:sesli_defter/services/turkish_parser.dart';

void main() {
  group('TurkishParser - real spoken Turkish accounting phrases', () {
    test('parses exact user example: Mehmet receivable with bin', () {
      final res =
          TurkishParser.parse("Mehmet'e bugün çalıştım 6 bin TL alacak var");
      expect(res.type, EntryType.receivable);
      expect(res.amount, 6000);
      expect(res.personName, 'Mehmet');
      expect(res.note.toLowerCase(), contains('çalıştım'));
    });

    test('parses colloquial spelling without apostrophe: mehmete alıcak var',
        () {
      final res =
          TurkishParser.parse('mehmete bugün çalıştım 6 bin tl alıcak var');
      expect(res.type, EntryType.receivable);
      expect(res.amount, 6000);
      expect(res.personName, 'Mehmet');
    });

    test('parses collection from person as income', () {
      final res = TurkishParser.parse("Mehmet'ten 2 bin TL aldım");
      expect(res.type, EntryType.income);
      expect(res.amount, 2000);
      expect(res.personName, 'Mehmet');
    });

    test('parses material purchase with aldim as expense (not income)', () {
      final res = TurkishParser.parse('Nalburdan 450 liraya boya aldım');
      expect(res.type, EntryType.expense);
      expect(res.amount, 450);
      expect(res.personName, 'Nalbur');
    });

    test('parses fuel purchase as expense', () {
      final res = TurkishParser.parse('1250,50 tl mazot aldım');
      expect(res.type, EntryType.expense);
      expect(res.amount, 1250.5);
    });

    test('parses payment to person with bucuk bin as expense', () {
      final res = TurkishParser.parse('Hasan abiye 1 buçuk bin verdim');
      expect(res.type, EntryType.expense);
      expect(res.amount, 1500);
      expect(res.personName, 'Hasan Abi');
    });

    test('parses payable (borcum var) with spoken number words', () {
      final res = TurkishParser.parse("Ali'ye iki yüz elli lira borcum var");
      expect(res.type, EntryType.payable);
      expect(res.amount, 250);
      expect(res.personName, 'Ali');
    });

    test('parses spoken multi-part Turkish number words', () {
      final res = TurkishParser.parse('üç bin beş yüz lira yevmiye aldım');
      expect(res.type, EntryType.income);
      expect(res.amount, 3500);
    });

    test('parses thousand separator dot format 3.500 TL', () {
      final res = TurkishParser.parse(
        "İSMAİL'e 3.500 TL iş yaptım alacağım var",
        knownPeople: const ['İsmail'],
      );
      expect(res.type, EntryType.receivable);
      expect(res.amount, 3500);
      expect(res.personName, 'İsmail');
    });

    test('parses third-person verdi as income from that person', () {
      final res = TurkishParser.parse('Ahmet 4 bin lira verdi');
      expect(res.type, EntryType.income);
      expect(res.amount, 4000);
      expect(res.personName, 'Ahmet');
    });

    test('parses decimal bin expression like 2,5 bin', () {
      final res = TurkishParser.parse("Kerem'den 2,5 bin lira tahsil ettim");
      expect(res.type, EntryType.income);
      expect(res.amount, 2500);
      expect(res.personName, 'Kerem');
    });

    test('parses bare calistim with amount as receivable', () {
      final res = TurkishParser.parse("Yusuf'a fayans için çalıştım 5000 lira");
      expect(res.type, EntryType.receivable);
      expect(res.amount, 5000);
      expect(res.personName, 'Yusuf');
    });

    test('parses verecegim var as payable', () {
      final res =
          TurkishParser.parse('Nalbur Mustafa ustaya 1800 TL vereceğim var');
      expect(res.type, EntryType.payable);
      expect(res.amount, 1800);
      expect(res.personName, contains('Mustafa'));
    });

    test('parses odedim as expense', () {
      final res = TurkishParser.parse('Elektrik faturası 920 TL ödedim');
      expect(res.type, EntryType.expense);
      expect(res.amount, 920);
    });

    test('parses harcadim as expense', () {
      final res = TurkishParser.parse('Marketten 350 lira harcadım');
      expect(res.type, EntryType.expense);
      expect(res.amount, 350);
    });

    test('parses kazanilan/gelen para as income', () {
      final res = TurkishParser.parse("Mustafa'dan 7500 lira geldi");
      expect(res.type, EntryType.income);
      expect(res.amount, 7500);
      expect(res.personName, 'Mustafa');
    });

    test('parses yuz word with digit like 5 yüz lira', () {
      final res = TurkishParser.parse("Veli'ye 5 yüz lira verdim");
      expect(res.type, EntryType.expense);
      expect(res.amount, 500);
      expect(res.personName, 'Veli');
    });

    test('parses single word bin as 1000', () {
      final res = TurkishParser.parse("Osman'dan bin lira aldım");
      expect(res.type, EntryType.income);
      expect(res.amount, 1000);
      expect(res.personName, 'Osman');
    });

    test('matches known person even without apostrophe', () {
      final res = TurkishParser.parse(
        'mehmetten 1500 tl aldım',
        knownPeople: const ['Mehmet', 'Ali'],
      );
      expect(res.type, EntryType.income);
      expect(res.amount, 1500);
      expect(res.personName, 'Mehmet');
    });

    test('does not crash when transcript has no amount', () {
      final res = TurkishParser.parse("Mehmet'e yarın gidilecek");
      expect(res.amount, isNull);
      expect(res.personName, 'Mehmet');
      expect(res.isConfident, isFalse);
    });

    test('does not crash on empty or whitespace transcript', () {
      final res = TurkishParser.parse('   ');
      expect(res.amount, isNull);
      expect(res.personName, isNull);
      expect(res.note, isEmpty);
      expect(res.isConfident, isFalse);
    });

    test('prefers currency-marked amount over trailing day/quantity counts', () {
      final res = TurkishParser.parse(
        "Mehmet'e 6 bin TL alacak var 3 gün çalıştım",
      );
      expect(res.amount, 6000);
      expect(res.type, EntryType.receivable);
      expect(res.personName, 'Mehmet');
    });

    test('does not treat indefinite article bir as 1 TL amount', () {
      final res = TurkishParser.parse("Mehmet'e bir iş yaptım");
      expect(res.amount, isNull);
      expect(res.personName, 'Mehmet');
    });

    test('parses compound digit bin + digit yuz like 6 bin 5 yüz lira', () {
      final res = TurkishParser.parse("Mehmet'e 6 bin 5 yüz lira alacak var");
      expect(res.amount, 6500);
    });

    test('parses comma thousands separator like 6,000 TL', () {
      final res = TurkishParser.parse("Mehmet'ten 6,000 TL aldım");
      expect(res.amount, 6000);
      expect(res.type, EntryType.income);
    });

    test('classifies explicit payment collection even when work topic mentions boya',
        () {
      final res =
          TurkishParser.parse("Boya işi için Mehmet'ten 2 bin ödeme aldım");
      expect(res.type, EntryType.income);
      expect(res.amount, 2000);
      expect(res.personName, 'Mehmet');
    });

    test('classifies inflected material nouns like mazotu as expense', () {
      final res = TurkishParser.parse('Mazotu 1500 TL aldım');
      expect(res.type, EntryType.expense);
      expect(res.amount, 1500);
    });

    test('preserves names ending in a/e before third-person verdi', () {
      final res = TurkishParser.parse('Mustafa 2 bin verdi');
      expect(res.type, EntryType.income);
      expect(res.amount, 2000);
      expect(res.personName, 'Mustafa');
    });
  });
}
