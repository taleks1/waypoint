import 'package:cloud_firestore/cloud_firestore.dart';

enum ReservationType { flight, accommodation, trainBus, carRental, taxi, otherTransport, restaurant, activity, other }

extension ReservationTypeLabel on ReservationType {
  String get label => switch (this) {
    ReservationType.flight => 'Flight',
    ReservationType.accommodation => 'Accommodation',
    ReservationType.trainBus => 'Train / Bus',
    ReservationType.carRental => 'Car rental',
    ReservationType.taxi => 'Taxi / Ride-hailing',
    ReservationType.otherTransport => 'Other transport',
    ReservationType.restaurant => 'Restaurant',
    ReservationType.activity => 'Activity / Tour',
    ReservationType.other => 'Other',
  };

  bool get isTransport => switch (this) {
    ReservationType.flight || ReservationType.trainBus || ReservationType.carRental ||
      ReservationType.taxi || ReservationType.otherTransport => true,
    _ => false,
  };

  String get expenseCategory => switch (this) {
    ReservationType.flight || ReservationType.trainBus || ReservationType.carRental ||
      ReservationType.taxi || ReservationType.otherTransport => 'Transport',
    ReservationType.accommodation => 'Stay',
    ReservationType.restaurant => 'Food',
    ReservationType.activity => 'Activities',
    ReservationType.other => 'Other',
  };
}

/// Dates and times are local calendar values at the booking location,
/// not converted to the device's time zone.
class TripReservation {
  const TripReservation({
    required this.id,
    required this.type,
    required this.title,
    required this.date,
    this.endDate,
    this.startTime = '',
    this.endTime = '',
    this.provider = '',
    this.reference = '',
    this.from = '',
    this.to = '',
    this.address = '',
    this.url = '',
    this.notes = '',
    this.addToItinerary = false,
    this.intercity = false,
    this.flightNumber = '',
    this.departureAirport = '',
    this.arrivalAirport = '',
    this.departureTerminal = '',
    this.arrivalTerminal = '',
    this.roomType = '',
    this.guestDetails = '',
  });

  final String id;
  final ReservationType type;
  final String title;
  final DateTime date;
  final DateTime? endDate;
  final String startTime;
  final String endTime;
  final String provider;
  final String reference;
  final String from;
  final String to;
  final String address;
  final String url;
  final String notes;
  final bool addToItinerary;
  final bool intercity;
  final String flightNumber;
  final String departureAirport;
  final String arrivalAirport;
  final String departureTerminal;
  final String arrivalTerminal;
  final String roomType;
  final String guestDetails;

  /// Calendar nights, not elapsed hours (local dates can cross DST).
  int? get nights {
    if (type != ReservationType.accommodation || endDate == null) return null;
    final start = DateTime.utc(date.year, date.month, date.day);
    final end = DateTime.utc(endDate!.year, endDate!.month, endDate!.day);
    return end.difference(start).inDays;
  }

  static bool validAirportCode(String value) =>
      value.isEmpty || RegExp(r'^[A-Z]{3}$').hasMatch(value);


  bool get isTransport => type.isTransport;

  static String dayKey(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  /// Reservation dates are fixed independently of trip edits.
  /// Warn when a saved booking no longer falls inside the trip date range.
  bool outsideTripDates(DateTime start, DateTime end) =>
      dayKey(date).compareTo(dayKey(start)) < 0 ||
      dayKey(endDate ?? date).compareTo(dayKey(end)) > 0;

  static DateTime parseDay(String value) {
    final parsed = DateTime.parse(value);
    final day = DateTime(parsed.year, parsed.month, parsed.day);
    if (dayKey(day) != value) {
      throw FormatException('Invalid reservation date', value);
    }
    return day;
  }

  static bool validTime(String value) =>
      value.isEmpty || RegExp(r'^([01][0-9]|2[0-3]):[0-5][0-9]$').hasMatch(value);

  static bool validUrl(String value) {
    if (value.isEmpty) return true;
    if (RegExp(r'\s').hasMatch(value)) return false;
    final uri = Uri.tryParse(value);
    return uri != null && (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty && uri.userInfo.isEmpty;
  }

  String? validate() {
    if (title.trim().isEmpty || title.trim().length > 160) return 'Enter a booking name (up to 160 characters).';
    if (endDate != null && dayKey(endDate!).compareTo(dayKey(date)) < 0) {
      return 'End date cannot be before the start date.';
    }
    if (intercity && (!isTransport || from.trim().isEmpty || to.trim().isEmpty)) {
      return 'Enter both cities for intercity transport.';
    }
    if (!validTime(startTime) || !validTime(endTime)) return 'Enter a valid local time.';
    if (!validAirportCode(departureAirport) || !validAirportCode(arrivalAirport)) {
      return 'Enter a valid three-letter airport code.';
    }
    if ([flightNumber, departureTerminal, arrivalTerminal].any((v) => v.length > 40) ||
        [roomType, guestDetails].any((v) => v.length > 160)) {
      return 'One or more flight or stay details are too long.';
    }
    if (type != ReservationType.flight &&
        [flightNumber, departureAirport, arrivalAirport, departureTerminal, arrivalTerminal].any((v) => v.isNotEmpty)) {
      return 'Flight details are only available for flights.';
    }
    if (type != ReservationType.accommodation && (roomType.isNotEmpty || guestDetails.isNotEmpty)) {
      return 'Room details are only available for accommodation.';
    }
    if (!validUrl(url)) return 'Enter a valid http or https booking link.';
    if ([provider, reference, from, to, address].any((v) => v.length > 300) ||
        url.length > 2048 || notes.length > 2000) {
      return 'One or more details are too long.';
    }
    return null;
  }

  Map<String, dynamic> toMap() => {
    'type': type.name,
    'title': title.trim(),
    'date': dayKey(date),
    'endDate': endDate == null ? null : dayKey(endDate!),
    'startTime': startTime,
    'endTime': endTime,
    'provider': provider.trim(),
    'reference': reference.trim(),
    'from': from.trim(),
    'to': to.trim(),
    'address': address.trim(),
    'url': url.trim(),
    'notes': notes.trim(),
    'addToItinerary': addToItinerary,
    'intercity': intercity,
    'flightNumber': flightNumber.trim(),
    'departureAirport': departureAirport.trim(),
    'arrivalAirport': arrivalAirport.trim(),
    'departureTerminal': departureTerminal.trim(),
    'arrivalTerminal': arrivalTerminal.trim(),
    'roomType': roomType.trim(),
    'guestDetails': guestDetails.trim(),
  };

  factory TripReservation.fromMap(String id, Map<String, dynamic> data) {
    return TripReservation(
      id: id,
      type: ReservationType.values.firstWhere((v) => v.name == data['type'], orElse: () => ReservationType.other),
      title: data['title'] as String? ?? '',
      date: parseDay(data['date'] as String),
      endDate: data['endDate'] is String ? parseDay(data['endDate'] as String) : null,
      startTime: data['startTime'] as String? ?? '',
      endTime: data['endTime'] as String? ?? '',
      provider: data['provider'] as String? ?? '',
      reference: data['reference'] as String? ?? '',
      from: data['from'] as String? ?? '',
      to: data['to'] as String? ?? '',
      address: data['address'] as String? ?? '',
      url: data['url'] as String? ?? '',
      notes: data['notes'] as String? ?? '',
      addToItinerary: data['addToItinerary'] == true,
      intercity: data['intercity'] == true,
      flightNumber: data['flightNumber'] as String? ?? '',
      departureAirport: data['departureAirport'] as String? ?? '',
      arrivalAirport: data['arrivalAirport'] as String? ?? '',
      departureTerminal: data['departureTerminal'] as String? ?? '',
      arrivalTerminal: data['arrivalTerminal'] as String? ?? '',
      roomType: data['roomType'] as String? ?? '',
      guestDetails: data['guestDetails'] as String? ?? '',
    );
  }

  factory TripReservation.fromDocument(DocumentSnapshot<Map<String, dynamic>> doc) =>
      TripReservation.fromMap(doc.id, doc.data()!);
}
