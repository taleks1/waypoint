/// Offline airline names and IATA designators for convenient manual entry.
/// This catalogue is not a source of live flight schedules, routes or tickets.
class AirlineEntry {
  const AirlineEntry(this.code, this.name, [this.aliases = const []]);
  final String code;
  final String name;
  final List<String> aliases;
}

class AirlineCatalog {
  static const entries = <AirlineEntry>[
    AirlineEntry('W6', 'Wizz Air'),
    AirlineEntry('FR', 'Ryanair'),
    AirlineEntry('U2', 'easyJet'),
    AirlineEntry('LH', 'Lufthansa'),
    AirlineEntry('OS', 'Austrian Airlines'),
    AirlineEntry('LX', 'SWISS'),
    AirlineEntry('BA', 'British Airways'),
    AirlineEntry('AF', 'Air France'),
    AirlineEntry('KL', 'KLM Royal Dutch Airlines', ['KLM']),
    AirlineEntry('TK', 'Turkish Airlines'),
    AirlineEntry('PC', 'Pegasus Airlines'),
    AirlineEntry('A3', 'Aegean Airlines'),
    AirlineEntry('AZ', 'ITA Airways'),
    AirlineEntry('IB', 'Iberia'),
    AirlineEntry('VY', 'Vueling'),
    AirlineEntry('TP', 'TAP Air Portugal'),
    AirlineEntry('LO', 'LOT Polish Airlines'),
    AirlineEntry('JU', 'Air Serbia'),
    AirlineEntry('OU', 'Croatia Airlines'),
    AirlineEntry('EW', 'Eurowings'),
    AirlineEntry('DY', 'Norwegian Air Shuttle', ['Norwegian']),
    AirlineEntry('SK', 'SAS Scandinavian Airlines', ['SAS']),
    AirlineEntry('AY', 'Finnair'),
    AirlineEntry('SN', 'Brussels Airlines'),
    AirlineEntry('HV', 'Transavia'),
    AirlineEntry('DE', 'Condor'),
    AirlineEntry('XQ', 'SunExpress'),
    AirlineEntry('BT', 'airBaltic'),
    AirlineEntry('EK', 'Emirates'),
    AirlineEntry('QR', 'Qatar Airways'),
    AirlineEntry('EY', 'Etihad Airways'),
    AirlineEntry('FZ', 'flydubai'),
    AirlineEntry('G9', 'Air Arabia'),
    AirlineEntry('SV', 'Saudia'),
    AirlineEntry('UA', 'United Airlines'),
    AirlineEntry('DL', 'Delta Air Lines'),
    AirlineEntry('AA', 'American Airlines'),
    AirlineEntry('B6', 'JetBlue'),
    AirlineEntry('WN', 'Southwest Airlines'),
    AirlineEntry('AC', 'Air Canada'),
    AirlineEntry('WS', 'WestJet'),
    AirlineEntry('LA', 'LATAM Airlines'),
    AirlineEntry('AV', 'Avianca'),
    AirlineEntry('CM', 'Copa Airlines'),
    AirlineEntry('AM', 'Aeromexico'),
    AirlineEntry('QF', 'Qantas'),
    AirlineEntry('VA', 'Virgin Australia'),
    AirlineEntry('SQ', 'Singapore Airlines'),
    AirlineEntry('TR', 'Scoot'),
    AirlineEntry('CX', 'Cathay Pacific'),
    AirlineEntry('MU', 'China Eastern Airlines'),
    AirlineEntry('CZ', 'China Southern Airlines'),
    AirlineEntry('CA', 'Air China'),
    AirlineEntry('NH', 'ANA All Nippon Airways', ['All Nippon Airways']),
    AirlineEntry('JL', 'Japan Airlines'),
    AirlineEntry('KE', 'Korean Air'),
    AirlineEntry('OZ', 'Asiana Airlines'),
    AirlineEntry('AI', 'Air India'),
    AirlineEntry('6E', 'IndiGo'),
  ];

  static List<AirlineEntry> search(String query) {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) return entries.take(35).toList();
    int? relevance(AirlineEntry entry) {
      final code = entry.code.toLowerCase(), name = entry.name.toLowerCase();
      if (needle == code || needle == name) return 0;
      if (code.startsWith(needle)) return 1;
      if (name.startsWith(needle)) return 2;
      if (name.contains(needle)) return 3;
      if (entry.aliases.any((alias) => alias.toLowerCase().contains(needle))) return 4;
      return null;
    }
    final matches = <({AirlineEntry airline, int rank})>[];
    for (final airline in entries) {
      final score = relevance(airline);
      if (score != null) matches.add((airline: airline, rank: score));
    }
    matches.sort((a, b) {
      final result = a.rank.compareTo(b.rank);
      return result != 0 ? result : a.airline.name.compareTo(b.airline.name);
    });
    return matches.take(35).map((item) => item.airline).toList();
  }

  /// Prefix a manually entered numeric flight number only after airline selection.
  /// Never claim this number actually operates on the selected date.
  static String numberFor(AirlineEntry entry, String input) {
    final value = input.trim();
    if (entry.code.isEmpty || !RegExp(r'^\\d{1,5}[A-Za-z]?$').hasMatch(value)) return value;
    return '${entry.code} $value';
  }
}
