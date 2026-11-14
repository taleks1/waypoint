# Airport and city-code catalogue

The bundled `airports.json` is adapted from Alexander Bilz's **Airports** dataset:
https://github.com/lxndrblz/Airports

Source files: airports.csv (blob e2434d9041840f630d6aa00faad4e0744f52735a), citycodes.csv (blob 336bc20e0ce6780e147f045bc1e9702491878441).
License: Creative Commons Attribution-ShareAlike 4.0 International (CC BY-SA 4.0).
https://creativecommons.org/licenses/by-sa/4.0/

Changes: selected IATA airport (AP) and metropolitan city (CC) rows, removed unrelated fields,
added English country names and city-name fallbacks, and converted to a compact JSON array.
Each entry is [IATA code, name, city, country code, country name, city code, metropolitan flag].
The adapted catalogue is distributed under CC BY-SA 4.0. See airports-LICENSE.md.
The catalogue is for search selection only; providers determine actual routes and availability.
