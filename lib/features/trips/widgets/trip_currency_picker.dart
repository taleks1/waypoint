import 'package:flutter/material.dart';

import '../../../shared/widgets/waypoint_form_style.dart';

const popularTripCurrencies = [
  'MKD', 'EUR', 'USD', 'GBP', 'CHF', 'CAD', 'AUD', 'JPY', 'TRY',
  'RSD', 'ALL', 'BAM', 'BGN', 'CNY', 'AED', 'SEK', 'NOK', 'DKK',
];

const otherTripCurrencies = [
  'AFN', 'AMD', 'ANG', 'AOA', 'ARS', 'AWG', 'AZN', 'BBD', 'BDT',
  'BHD', 'BIF', 'BMD', 'BND', 'BOB', 'BRL', 'BSD', 'BTN', 'BWP',
  'BYN', 'BZD', 'CDF', 'CLP', 'COP', 'CRC', 'CUP', 'CVE', 'CZK',
  'DJF', 'DOP', 'DZD', 'EGP', 'ERN', 'ETB', 'FJD', 'FKP', 'GEL',
  'GHS', 'GIP', 'GMD', 'GNF', 'GTQ', 'GYD', 'HKD', 'HNL', 'HTG',
  'HUF', 'IDR', 'ILS', 'INR', 'IQD', 'IRR', 'ISK', 'JMD', 'JOD',
  'KES', 'KGS', 'KHR', 'KMF', 'KPW', 'KRW', 'KWD', 'KYD', 'KZT',
  'LAK', 'LBP', 'LKR', 'LRD', 'LSL', 'LYD', 'MAD', 'MDL', 'MGA',
  'MMK', 'MNT', 'MOP', 'MRU', 'MUR', 'MVR', 'MWK', 'MXN', 'MYR',
  'MZN', 'NAD', 'NGN', 'NIO', 'NPR', 'NZD', 'OMR', 'PAB', 'PEN',
  'PGK', 'PHP', 'PKR', 'PLN', 'PYG', 'QAR', 'RON', 'RUB', 'RWF',
  'SAR', 'SBD', 'SCR', 'SDG', 'SGD', 'SHP', 'SLE', 'SOS', 'SRD',
  'SSP', 'STN', 'SVC', 'SYP', 'SZL', 'THB', 'TJS', 'TMT', 'TND',
  'TOP', 'TTD', 'TWD', 'TZS', 'UAH', 'UGX', 'UYU', 'UZS', 'VED',
  'VES', 'VND', 'VUV', 'WST', 'XAF', 'XCD', 'XCG', 'XOF', 'XPF',
  'YER', 'ZAR', 'ZMW', 'ZWG',
];

const tripCurrencyCodes = [...popularTripCurrencies, ...otherTripCurrencies];

const _names = {
  'MKD': 'Macedonian denar', 'EUR': 'Euro', 'USD': 'US dollar',
  'GBP': 'British pound', 'CHF': 'Swiss franc', 'CAD': 'Canadian dollar',
  'AUD': 'Australian dollar', 'JPY': 'Japanese yen', 'TRY': 'Turkish lira',
  'RSD': 'Serbian dinar', 'ALL': 'Albanian lek', 'BAM': 'Convertible mark',
  'BGN': 'Bulgarian lev (legacy)', 'CNY': 'Chinese yuan',
  'AED': 'UAE dirham', 'SEK': 'Swedish krona', 'NOK': 'Norwegian krone',
  'DKK': 'Danish krone', 'INR': 'Indian rupee', 'KRW': 'South Korean won',
  'MXN': 'Mexican peso', 'BRL': 'Brazilian real', 'PLN': 'Polish zloty',
  'CZK': 'Czech koruna', 'HUF': 'Hungarian forint', 'RON': 'Romanian leu',
  'NZD': 'New Zealand dollar', 'THB': 'Thai baht', 'SGD': 'Singapore dollar',
  'HKD': 'Hong Kong dollar', 'IDR': 'Indonesian rupiah',
  'ZAR': 'South African rand', 'EGP': 'Egyptian pound', 'SAR': 'Saudi riyal',
  'ILS': 'Israeli new shekel', 'VND': 'Vietnamese dong',
};

Future<String?> showTripCurrencyPicker(BuildContext context, String current) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (sheetContext) {
      var query = '';
      return StatefulBuilder(
        builder: (context, setSheetState) {
          bool matches(String code) {
            final search = query.trim().toLowerCase();
            return code.toLowerCase().contains(search) ||
                (_names[code] ?? '').toLowerCase().contains(search);
          }

          final popular = popularTripCurrencies.where(matches).toList();
          final others = [
            if (!tripCurrencyCodes.contains(current)) current,
            ...otherTripCurrencies,
          ].where(matches).toList();

          Widget currencyRow(String code) => ListTile(
            title: Text(code),
            subtitle: _names[code] == null ? null : Text(_names[code]!),
            trailing: code == current
                ? const Icon(Icons.check_rounded, color: Color(0xFF087E8B))
                : null,
            onTap: () => Navigator.pop(sheetContext, code),
          );

          return SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.75,
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: Column(
                children: [
                  const Text('Choose currency',
                    style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: TextField(
                      onChanged: (value) => setSheetState(() => query = value),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        labelText: 'Search currency',
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      children: [
                        if (popular.isNotEmpty) ...[
                          const Padding(
                            padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                            child: Text('Popular currencies',
                              style: TextStyle(fontWeight: FontWeight.w700)),
                          ),
                          for (final code in popular) currencyRow(code),
                        ],
                        if (others.isNotEmpty) ...[
                          const Padding(
                            padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                            child: Text('Other currencies',
                              style: TextStyle(fontWeight: FontWeight.w700)),
                          ),
                          for (final code in others) currencyRow(code),
                        ],
                        if (popular.isEmpty && others.isEmpty)
                          const Center(child: Text('No currencies found.')),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

class TripCurrencyField extends StatelessWidget {
  const TripCurrencyField({
    super.key,
    required this.currency,
    required this.onTap,
  });

  final String currency;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Choose currency',
    child: InkWell(
      onTap: onTap,
      child: InputDecorator(
        decoration: WaypointFormStyle.field('Currency').copyWith(
          enabled: onTap != null,
          suffixIcon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
          suffixIconConstraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        ),
        child: Text(currency, style: const TextStyle(
          fontSize: 16, fontWeight: FontWeight.w500,
        )),
      ),
    ),
  );
}
