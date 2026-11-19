import 'package:flutter/material.dart';

// Country/citizenship labels and common English demonyms, available offline.
const _nationalities = <String, String>{
  'Afghan': 'Afghanistan', 'Albanian': 'Albania', 'Algerian': 'Algeria',
  'Andorran': 'Andorra', 'Angolan': 'Angola', 'Antiguan and Barbudan': 'Antigua and Barbuda',
  'Argentine': 'Argentina', 'Armenian': 'Armenia', 'Australian': 'Australia',
  'Austrian': 'Austria', 'Azerbaijani': 'Azerbaijan', 'Bahamian': 'Bahamas',
  'Bahraini': 'Bahrain', 'Bangladeshi': 'Bangladesh', 'Barbadian': 'Barbados',
  'Belarusian': 'Belarus', 'Belgian': 'Belgium', 'Belizean': 'Belize',
  'Beninese': 'Benin', 'Bhutanese': 'Bhutan', 'Bolivian': 'Bolivia',
  'Bosnian and Herzegovinian': 'Bosnia and Herzegovina', 'Botswanan': 'Botswana',
  'Brazilian': 'Brazil', 'British': 'United Kingdom UK England Scotland Wales Northern Ireland',
  'Bruneian': 'Brunei', 'Bulgarian': 'Bulgaria', 'Burkinabé': 'Burkina Faso',
  'Burundian': 'Burundi', 'Cabo Verdean': 'Cabo Verde Cape Verde',
  'Cambodian': 'Cambodia', 'Cameroonian': 'Cameroon', 'Canadian': 'Canada',
  'Central African': 'Central African Republic', 'Chadian': 'Chad',
  'Chilean': 'Chile', 'Chinese': 'China', 'Colombian': 'Colombia',
  'Comorian': 'Comoros', 'Congolese (Republic of the Congo)': 'Congo Brazzaville',
  'Congolese (DR Congo)': 'Democratic Republic of the Congo Kinshasa',
  'Costa Rican': 'Costa Rica', 'Croatian': 'Croatia', 'Cuban': 'Cuba',
  'Cypriot': 'Cyprus', 'Czech': 'Czechia Czech Republic', 'Danish': 'Denmark',
  'Djiboutian': 'Djibouti', 'Dominican (Dominica)': 'Dominica',
  'Dominican (Dominican Republic)': 'Dominican Republic',
  'Dutch': 'Netherlands Holland', 'Ecuadorian': 'Ecuador', 'Egyptian': 'Egypt',
  'Emirati': 'United Arab Emirates UAE', 'Equatorial Guinean': 'Equatorial Guinea',
  'Eritrean': 'Eritrea', 'Estonian': 'Estonia', 'Eswatini (Swazi)': 'Eswatini Swaziland',
  'Ethiopian': 'Ethiopia', 'Fijian': 'Fiji', 'Filipino': 'Philippines',
  'Finnish': 'Finland', 'French': 'France', 'Gabonese': 'Gabon',
  'Gambian': 'Gambia', 'Georgian': 'Georgia', 'German': 'Germany',
  'Ghanaian': 'Ghana', 'Greek': 'Greece', 'Grenadian': 'Grenada',
  'Guatemalan': 'Guatemala', 'Guinean': 'Guinea', 'Guinea-Bissauan': 'Guinea-Bissau',
  'Guyanese': 'Guyana', 'Haitian': 'Haiti', 'Honduran': 'Honduras',
  'Hungarian': 'Hungary', 'Icelandic': 'Iceland', 'Indian': 'India',
  'Indonesian': 'Indonesia', 'Iranian': 'Iran', 'Iraqi': 'Iraq',
  'Irish': 'Ireland', 'Israeli': 'Israel', 'Italian': 'Italy',
  'Ivorian': 'Côte d’Ivoire Ivory Coast', 'Jamaican': 'Jamaica', 'Japanese': 'Japan',
  'Jordanian': 'Jordan', 'Kazakhstani': 'Kazakhstan', 'Kenyan': 'Kenya',
  'Kiribati (I-Kiribati)': 'Kiribati', 'Kosovar': 'Kosovo', 'Kuwaiti': 'Kuwait',
  'Kyrgyzstani': 'Kyrgyzstan', 'Lao': 'Laos', 'Latvian': 'Latvia',
  'Lebanese': 'Lebanon', 'Liberian': 'Liberia', 'Libyan': 'Libya',
  'Liechtensteiner': 'Liechtenstein', 'Lithuanian': 'Lithuania',
  'Luxembourgish': 'Luxembourg', 'Macedonian': 'North Macedonia Macedonia MK',
  'Malagasy': 'Madagascar', 'Malawian': 'Malawi', 'Malaysian': 'Malaysia',
  'Maldivian': 'Maldives', 'Malian': 'Mali', 'Maltese': 'Malta',
  'Marshallese': 'Marshall Islands', 'Mauritanian': 'Mauritania',
  'Mauritian': 'Mauritius', 'Mexican': 'Mexico', 'Micronesian': 'Micronesia',
  'Moldovan': 'Moldova', 'Monegasque': 'Monaco', 'Mongolian': 'Mongolia',
  'Montenegrin': 'Montenegro', 'Moroccan': 'Morocco', 'Mozambican': 'Mozambique',
  'Myanmar (Burmese)': 'Myanmar Burma', 'Namibian': 'Namibia', 'Nauruan': 'Nauru',
  'Nepali': 'Nepal', 'New Zealander': 'New Zealand', 'Nicaraguan': 'Nicaragua',
  'Nigerien': 'Niger', 'Nigerian': 'Nigeria', 'North Korean': 'North Korea',
  'Norwegian': 'Norway', 'Omani': 'Oman', 'Pakistani': 'Pakistan',
  'Palauan': 'Palau', 'Palestinian': 'Palestine', 'Panamanian': 'Panama',
  'Papua New Guinean': 'Papua New Guinea', 'Paraguayan': 'Paraguay',
  'Peruvian': 'Peru', 'Polish': 'Poland', 'Portuguese': 'Portugal',
  'Qatari': 'Qatar', 'Romanian': 'Romania', 'Russian': 'Russia',
  'Rwandan': 'Rwanda', 'Saint Kitts and Nevis citizen': 'Saint Kitts and Nevis',
  'Saint Lucian': 'Saint Lucia', 'Saint Vincentian': 'Saint Vincent and the Grenadines',
  'Salvadoran': 'El Salvador', 'Samoan': 'Samoa', 'San Marinese': 'San Marino',
  'São Toméan': 'São Tomé and Príncipe Sao Tome', 'Saudi Arabian': 'Saudi Arabia',
  'Senegalese': 'Senegal', 'Serbian': 'Serbia', 'Seychellois': 'Seychelles',
  'Sierra Leonean': 'Sierra Leone', 'Singaporean': 'Singapore',
  'Slovak': 'Slovakia', 'Slovenian': 'Slovenia', 'Solomon Islander': 'Solomon Islands',
  'Somali': 'Somalia', 'South African': 'South Africa', 'South Korean': 'South Korea',
  'South Sudanese': 'South Sudan', 'Spanish': 'Spain', 'Sri Lankan': 'Sri Lanka',
  'Sudanese': 'Sudan', 'Surinamese': 'Suriname', 'Swedish': 'Sweden',
  'Swiss': 'Switzerland', 'Syrian': 'Syria', 'Taiwanese': 'Taiwan',
  'Tajikistani': 'Tajikistan', 'Tanzanian': 'Tanzania', 'Thai': 'Thailand',
  'Timorese': 'Timor-Leste East Timor', 'Togolese': 'Togo', 'Tongan': 'Tonga',
  'Trinidadian and Tobagonian': 'Trinidad and Tobago', 'Tunisian': 'Tunisia',
  'Turkish': 'Türkiye Turkey', 'Turkmen': 'Turkmenistan', 'Tuvaluan': 'Tuvalu',
  'Ugandan': 'Uganda', 'Ukrainian': 'Ukraine', 'American': 'United States USA US',
  'Uruguayan': 'Uruguay', 'Uzbekistani': 'Uzbekistan', 'Vanuatuan': 'Vanuatu',
  'Vatican citizen': 'Vatican City Holy See', 'Venezuelan': 'Venezuela',
  'Vietnamese': 'Vietnam', 'Yemeni': 'Yemen', 'Zambian': 'Zambia',
  'Zimbabwean': 'Zimbabwe', 'Basotho': 'Lesotho',
  'Stateless': 'No citizenship',
};

List<String> matchingNationalities(String query, {String current = ''}) {
  final search = query.trim().toLowerCase();
  final values = <String>{..._nationalities.keys, if (current.trim().isNotEmpty) current.trim()};
  return values.where((name) => name.toLowerCase().contains(search) ||
      (_nationalities[name] ?? '').toLowerCase().contains(search)).toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
}

/// Returns null when dismissed, or an empty string for Not set.
Future<String?> showNationalityPicker(BuildContext context, String current) {
  return showModalBottomSheet<String>(
    context: context, isScrollControlled: true, useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _NationalityPicker(current: current),
  );
}

class _NationalityPicker extends StatefulWidget {
  const _NationalityPicker({required this.current});
  final String current;
  @override
  State<_NationalityPicker> createState() => _NationalityPickerState();
}

class _NationalityPickerState extends State<_NationalityPicker> {
  String _query = '';
  @override
  Widget build(BuildContext context) {
    final options = matchingNationalities(_query, current: widget.current);
    final height = MediaQuery.sizeOf(context).height * 0.78;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: height,
        child: Column(
          children: [
            const Text('Choose nationality', style: TextStyle(
              color: Color(0xFF16425B), fontSize: 22, fontWeight: FontWeight.w800)),
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                key: const Key('nationality-search'),
                onChanged: (value) => setState(() => _query = value),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  labelText: 'Search nationality or country',
                ),
              ),
            ),
            Expanded(
              child: ListView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  if (_query.trim().isEmpty)
                    ListTile(
                      title: const Text('Not set'),
                      trailing: widget.current.isEmpty
                          ? const Icon(Icons.check, color: Color(0xFF087E8B)) : null,
                      onTap: () => Navigator.pop(context, ''),
                    ),
                  for (final name in options)
                    ListTile(
                      title: Text(name),
                      trailing: name == widget.current
                          ? const Icon(Icons.check, color: Color(0xFF087E8B)) : null,
                      onTap: () => Navigator.pop(context, name),
                    ),
                  if (options.isEmpty)
                    const Padding(padding: EdgeInsets.all(24),
                      child: Center(child: Text('No nationalities found.'))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
