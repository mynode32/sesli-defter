import 'package:sesli_defter/models/ledger_entry.dart';

class ParsedEntry {
  const ParsedEntry({
    required this.type,
    required this.amount,
    required this.personName,
    required this.note,
    required this.rawTranscript,
    required this.isConfident,
  });

  final EntryType type;
  final double? amount;
  final String? personName;
  final String note;
  final String rawTranscript;
  final bool isConfident;
}

class TurkishParser {
  static const Map<String, int> _unitWords = {
    'sıfır': 0,
    'bir': 1,
    'iki': 2,
    'üç': 3,
    'dört': 4,
    'beş': 5,
    'altı': 6,
    'yedi': 7,
    'sekiz': 8,
    'dokuz': 9,
  };

  static const Map<String, int> _tenWords = {
    'on': 10,
    'yirmi': 20,
    'otuz': 30,
    'kırk': 40,
    'elli': 50,
    'altmış': 60,
    'yetmiş': 70,
    'seksen': 80,
    'doksan': 90,
  };

  static const Set<String> _expensePurchaseHints = {
    'boya',
    'mazot',
    'benzin',
    'yakıt',
    'malzeme',
    'nalbur',
    'nalburdan',
    'market',
    'marketten',
    'çimento',
    'fayans',
    'alçı',
    'sıva',
    'vida',
    'çivi',
    'kablo',
    'borular',
    'boru',
    'fatura',
    'faturası',
    'elektrik',
    'su',
    'doğalgaz',
    'yemek',
    'ekmek',
    'çay',
    'kahvaltı',
    'alet',
    'takım',
    'parça',
    'kum',
    'harç',
    'tuğla',
    'demir',
    'tahta',
    'kereste',
    'silikon',
    'macun',
    'fırça',
    'rulo',
    'tiner',
    'tamir',
    'bakım',
    'lastik',
    'liraya',
    'tlye',
    "tl'ye",
  };

  static const Set<String> _nonPersonWords = {
    'bugün',
    'bugun',
    'dün',
    'dun',
    'yarın',
    'yarin',
    'şimdi',
    'simdi',
    'sabah',
    'akşam',
    'aksam',
    'öğlen',
    'oglen',
    'ev',
    'eve',
    'evde',
    'evden',
    'iş',
    'is',
    'işe',
    'ise',
    'işten',
    'isten',
    'para',
    'lira',
    'liraya',
    'tl',
    'tlye',
    'bin',
    'yüz',
    'yuz',
    'buçuk',
    'bucuk',
    'alacak',
    'alıcak',
    'alacağım',
    'alıcağım',
    'borç',
    'borcum',
    'vereceğim',
    'verdim',
    'aldım',
    'verdi',
    'geldi',
    'ödedim',
    'harcadım',
    'çalıştım',
    'calistim',
    'yaptım',
    'yaptim',
    'var',
    'yok',
    'için',
    'icin',
    'ile',
    've',
    'ya',
    'da',
    'de',
    'fatura',
    'faturası',
    'elektrik',
    'su',
    'mazot',
    'benzin',
    'boya',
    'fayans',
    'yevmiye',
    'tahsil',
    'ettim',
    'ödeme',
    'odeme',
    'masraf',
    'gider',
    'gelir',
    'malzeme',
    'market',
    'marketten',
    'markete',
  };

  static const Map<String, String> _honorificSuffixMap = {
    'abiye': 'Abi',
    'abiden': 'Abi',
    'abim': 'Abi',
    'abime': 'Abi',
    'abimden': 'Abi',
    'abi': 'Abi',
    'ustaya': 'Usta',
    'ustadan': 'Usta',
    'usta': 'Usta',
    'beye': 'Bey',
    'beyden': 'Bey',
    'bey': 'Bey',
    'hanıma': 'Hanım',
    'hanımdan': 'Hanım',
    'hanım': 'Hanım',
    'amcaya': 'Amca',
    'amcadan': 'Amca',
    'amca': 'Amca',
    'dayıya': 'Dayı',
    'dayıdan': 'Dayı',
    'dayı': 'Dayı',
  };

  static ParsedEntry parse(
    String transcript, {
    List<String> knownPeople = const [],
  }) {
    final cleaned = transcript.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (cleaned.isEmpty) {
      return const ParsedEntry(
        type: EntryType.expense,
        amount: null,
        personName: null,
        note: '',
        rawTranscript: '',
        isConfident: false,
      );
    }

    final lower = turkishLowerCase(cleaned);
    final amount = _extractAmount(lower);
    final typeResult = _detectType(lower);
    final personName = _extractPerson(cleaned, knownPeople);
    final note = _buildNote(cleaned);

    return ParsedEntry(
      type: typeResult.$1,
      amount: amount,
      personName: personName,
      note: note,
      rawTranscript: cleaned,
      isConfident: amount != null && amount > 0 && typeResult.$2,
    );
  }

  static (EntryType, bool) _detectType(String lower) {
    final normalized = normalizeTurkishKey(lower);

    // 1. Receivable ("alacak var", "alacağım var", "çalıştım")
    if (_containsAny(normalized, const [
          'alacagim',
          'alicagim',
          'alacak var',
          'alicak var',
          'hak edis',
          'hakedis',
        ]) ||
        RegExp(r'\b(alacak|alicak)\b').hasMatch(normalized)) {
      return (EntryType.receivable, true);
    }

    // 2. Payable ("borcum var", "vereceğim var")
    if (_containsAny(normalized, const [
      'borcum',
      'verecegim',
      'vericem',
      'vericegim',
      'borclandim',
      'borc var',
    ])) {
      return (EntryType.payable, true);
    }

    final hasAldim = RegExp(r'\b(aldim|aldik)\b').hasMatch(normalized);
    final hasVerdiThirdPerson = RegExp(r'\bverdi\b').hasMatch(normalized);
    final hasCalistim = RegExp(
      r'\b(calistim|is yaptim|tamir ettim|boyadim|dosedim)\b',
    ).hasMatch(normalized);

    // "Yusuf'a fayans için çalıştım 5000 lira" (without aldım/verdi) => receivable
    if (hasCalistim && !hasAldim && !hasVerdiThirdPerson) {
      return (EntryType.receivable, true);
    }

    // 3. Explicit Expense verbs
    if (_containsAny(normalized, const [
      'verdim',
      'odedim',
      'harcadim',
      'masraf',
      'gider',
    ])) {
      return (EntryType.expense, true);
    }

    // 4. "aldım" disambiguation: purchasing materials/goods vs collecting money
    if (hasAldim) {
      final words = lower
          .replaceAll(RegExp(r"[^\p{L}\p{N}']+", unicode: true), ' ')
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .toList();

      final hasPurchaseHint = words.any(_expensePurchaseHints.contains) ||
          lower.contains('liraya') ||
          lower.contains("tl'ye") ||
          lower.contains('tlye');

      if (hasPurchaseHint) {
        return (EntryType.expense, true);
      }
      return (EntryType.income, true);
    }

    // 5. Explicit Income verbs
    if (_containsAny(normalized, const [
          'tahsil',
          'geldi',
          'kazandim',
          'yevmiye',
          'odeme aldim',
        ]) ||
        hasVerdiThirdPerson) {
      return (EntryType.income, true);
    }

    return (EntryType.expense, false);
  }

  static bool _containsAny(String haystack, List<String> needles) {
    for (final needle in needles) {
      if (haystack.contains(needle)) return true;
    }
    return false;
  }

  static double? _extractAmount(String lower) {
    // Tokenize keeping numbers with dots/commas intact.
    final rawTokens = lower
        .replaceAll('₺', ' ')
        .replaceAll(RegExp(r"[^\p{L}\p{N}.,']+", unicode: true), ' ')
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();

    double? best;
    var i = 0;
    while (i < rawTokens.length) {
      final parsed = _tryParseNumberSequence(rawTokens, i);
      if (parsed != null) {
        final (value, consumed) = parsed;
        if (value > 0) {
          best = value;
          i += consumed;
          continue;
        }
      }
      i++;
    }
    return best;
  }

  static (double, int)? _tryParseNumberSequence(
    List<String> tokens,
    int start,
  ) {
    final first = tokens[start];

    // Case A: Starts with a numeric literal (e.g. "6", "3.500", "1250,50", "2,5")
    final numeric = _parseNumericToken(first);
    if (numeric != null) {
      var consumed = 1;
      var value = numeric;

      // Check "1 buçuk bin" or "1 buçuk"
      if (start + consumed < tokens.length &&
          _isBucuk(tokens[start + consumed])) {
        value += 0.5;
        consumed++;
      }

      if (start + consumed < tokens.length) {
        final next = tokens[start + consumed];
        if (next == 'bin') {
          value *= 1000;
          consumed++;
          // Check trailing hundreds/tens after "bin" (e.g., "6 bin 500" or "6 bin beş yüz")
          if (start + consumed < tokens.length) {
            final tail = _tryParseSubThousand(tokens, start + consumed);
            if (tail != null) {
              value += tail.$1;
              consumed += tail.$2;
            }
          }
        } else if (next == 'yüz' || next == 'yuz') {
          value *= 100;
          consumed++;
          if (start + consumed < tokens.length) {
            final tail = _tryParseSubHundred(tokens, start + consumed);
            if (tail != null) {
              value += tail.$1;
              consumed += tail.$2;
            }
          }
        }
      }
      return (value, consumed);
    }

    // Case B: Starts with Turkish number words ("üç bin beş yüz", "iki yüz elli", "bin")
    if (_isNumberWord(first)) {
      var idx = start;
      double total = 0;
      double current = 0;
      var matchedAny = false;

      while (idx < tokens.length) {
        final tok = tokens[idx];
        if (_unitWords.containsKey(tok)) {
          current += _unitWords[tok]!;
          matchedAny = true;
          idx++;
        } else if (_tenWords.containsKey(tok)) {
          current += _tenWords[tok]!;
          matchedAny = true;
          idx++;
        } else if (_isBucuk(tok) && matchedAny) {
          current += 0.5;
          idx++;
        } else if (tok == 'yüz' || tok == 'yuz') {
          current = (current == 0 ? 1 : current) * 100;
          matchedAny = true;
          idx++;
        } else if (tok == 'bin') {
          total += (current == 0 ? 1 : current) * 1000;
          current = 0;
          matchedAny = true;
          idx++;
        } else {
          break;
        }
      }

      total += current;
      if (matchedAny && total > 0) {
        return (total, idx - start);
      }
    }

    return null;
  }

  static (double, int)? _tryParseSubThousand(List<String> tokens, int start) {
    final numeric = _parseNumericToken(tokens[start]);
    if (numeric != null && numeric < 1000) {
      return (numeric, 1);
    }
    if (_isNumberWord(tokens[start]) && tokens[start] != 'bin') {
      final sub = _tryParseNumberSequence(tokens, start);
      if (sub != null && sub.$1 < 1000) {
        return sub;
      }
    }
    return null;
  }

  static (double, int)? _tryParseSubHundred(List<String> tokens, int start) {
    final numeric = _parseNumericToken(tokens[start]);
    if (numeric != null && numeric < 100) {
      return (numeric, 1);
    }
    final tok = tokens[start];
    if (_tenWords.containsKey(tok)) {
      double val = _tenWords[tok]!.toDouble();
      var consumed = 1;
      if (start + 1 < tokens.length &&
          _unitWords.containsKey(tokens[start + 1])) {
        val += _unitWords[tokens[start + 1]]!;
        consumed++;
      }
      return (val, consumed);
    }
    if (_unitWords.containsKey(tok)) {
      return (_unitWords[tok]!.toDouble(), 1);
    }
    return null;
  }

  static bool _isBucuk(String token) => token == 'buçuk' || token == 'bucuk';

  static bool _isNumberWord(String token) {
    return _unitWords.containsKey(token) ||
        _tenWords.containsKey(token) ||
        token == 'yüz' ||
        token == 'yuz' ||
        token == 'bin';
  }

  static double? _parseNumericToken(String raw) {
    final cleaned = raw.replaceAll("'", '');
    if (!RegExp(r'^\d+([.,]\d+)*$').hasMatch(cleaned)) return null;

    // Turkish thousands format: "3.500" or "12.000.000"
    if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(cleaned)) {
      return double.tryParse(cleaned.replaceAll('.', ''));
    }
    // Turkish thousands with comma decimal: "3.500,50"
    if (RegExp(r'^\d{1,3}(\.\d{3})+,\d{1,2}$').hasMatch(cleaned)) {
      return double.tryParse(
        cleaned.replaceAll('.', '').replaceAll(',', '.'),
      );
    }
    // Comma decimal: "1250,50" or "2,5"
    if (cleaned.contains(',')) {
      return double.tryParse(cleaned.replaceAll(',', '.'));
    }
    return double.tryParse(cleaned);
  }

  static String? _extractPerson(String original, List<String> knownPeople) {
    final rawTokens = original
        .replaceAll(RegExp(r"[^\p{L}\p{N}'’-]+", unicode: true), ' ')
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();

    if (rawTokens.isEmpty) return null;

    // 1. Check known people first (Turkish-normalized prefix match)
    if (knownPeople.isNotEmpty) {
      final knownByKey = <String, String>{
        for (final p in knownPeople)
          if (normalizeTurkishKey(p).isNotEmpty) normalizeTurkishKey(p): p,
      };
      for (final token in rawTokens) {
        final stem = _stripTurkishCaseSuffix(token);
        final stemKey = normalizeTurkishKey(stem);
        if (knownByKey.containsKey(stemKey)) {
          return knownByKey[stemKey];
        }
        final fullKey = normalizeTurkishKey(token.replaceAll("'", ''));
        if (knownByKey.containsKey(fullKey)) {
          return knownByKey[fullKey];
        }
      }
    }

    // 2. Honorific pattern: "Hasan abiye", "Nalbur Mustafa ustaya"
    for (var i = 1; i < rawTokens.length; i++) {
      final lowerTok = turkishLowerCase(rawTokens[i].replaceAll("'", ''));
      final honorific = _honorificSuffixMap[lowerTok];
      if (honorific != null) {
        final prevRaw = rawTokens[i - 1];
        if (_isValidNameToken(prevRaw)) {
          final parts = <String>[];
          if (i >= 2 && _isValidNameToken(rawTokens[i - 2])) {
            final prefixLower = turkishLowerCase(rawTokens[i - 2]);
            if (prefixLower == 'nalbur' ||
                prefixLower == 'elektrikçi' ||
                prefixLower == 'tesisatçı') {
              parts.add(capitalizeTurkishWords(rawTokens[i - 2]));
            }
          }
          parts.add(capitalizeTurkishWords(prevRaw));
          parts.add(honorific);
          return parts.join(' ');
        }
      }
    }

    // 3. Apostrophe-suffixed proper noun: "Mehmet'e", "Mehmet'ten", "İSMAİL'e"
    for (final token in rawTokens) {
      final normalizedQuote = token.replaceAll('’', "'");
      final apostropheIndex = normalizedQuote.indexOf("'");
      if (apostropheIndex >= 2) {
        final stem = normalizedQuote.substring(0, apostropheIndex);
        final suffix = turkishLowerCase(
          normalizedQuote.substring(apostropheIndex + 1),
        );
        if (_isPersonCaseSuffix(suffix) && _isValidNameToken(stem)) {
          return capitalizeTurkishWords(stem);
        }
      }
    }

    // 4. Non-apostrophe suffixed person/place: "mehmete", "mehmetten", "nalburdan"
    for (final token in rawTokens) {
      final lowerTok = turkishLowerCase(token);
      if (_nonPersonWords.contains(lowerTok)) continue;
      if (RegExp(r'\d').hasMatch(lowerTok)) continue;

      final stripped = _stripTurkishCaseSuffix(token);
      if (stripped != token &&
          stripped.length >= 3 &&
          _isValidNameToken(stripped)) {
        return capitalizeTurkishWords(stripped);
      }
    }

    // 5. Third-person subject before "verdi": "Ahmet 4 bin lira verdi"
    final lowerFull = turkishLowerCase(original);
    if (RegExp(r'\bverdi\b').hasMatch(lowerFull)) {
      final first = rawTokens.first;
      if (_isValidNameToken(first) &&
          !RegExp(r'\d').hasMatch(first) &&
          !_isNumberWord(turkishLowerCase(first))) {
        return capitalizeTurkishWords(first);
      }
    }

    return null;
  }

  static bool _isPersonCaseSuffix(String suffix) {
    const valid = {
      'e',
      'a',
      'ye',
      'ya',
      'ten',
      'tan',
      'den',
      'dan',
      'te',
      'ta',
      'de',
      'da',
      'in',
      'ın',
      'un',
      'ün',
      'nin',
      'nın',
      'nun',
      'nün',
    };
    return valid.contains(suffix);
  }

  static String _stripTurkishCaseSuffix(String token) {
    final normalizedQuote = token.replaceAll('’', "'");
    if (normalizedQuote.contains("'")) {
      return normalizedQuote.split("'").first;
    }

    final lower = turkishLowerCase(normalizedQuote);
    // Longest suffixes first to avoid stripping only 'e' from 'ten'
    const suffixes = ['ten', 'tan', 'den', 'dan', 'ye', 'ya', 'e', 'a'];
    for (final suffix in suffixes) {
      if (lower.endsWith(suffix) && lower.length - suffix.length >= 3) {
        final stem = normalizedQuote.substring(
          0,
          normalizedQuote.length - suffix.length,
        );
        // Avoid stripping verbs or common words ending in e/a
        final stemLower = turkishLowerCase(stem);
        if (suffix.length == 1 &&
            (stemLower.endsWith('lir') ||
                stemLower.endsWith('boy') ||
                stemLower.endsWith('par') ||
                stemLower.endsWith('fatur'))) {
          continue;
        }
        return stem;
      }
    }
    return normalizedQuote;
  }

  static bool _isValidNameToken(String token) {
    final lower = turkishLowerCase(token);
    if (lower.length < 2) return false;
    if (RegExp(r'\d').hasMatch(lower)) return false;
    if (_nonPersonWords.contains(lower)) return false;
    if (_isNumberWord(lower)) return false;
    return true;
  }

  static String _buildNote(String original) {
    final trimmed = original.trim();
    if (trimmed.isEmpty) return '';
    return trimmed[0].toUpperCase() + trimmed.substring(1);
  }
}
