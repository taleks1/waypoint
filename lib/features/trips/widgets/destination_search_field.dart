import 'dart:async';

import 'package:flutter/material.dart';

import '../services/destination_search_service.dart';

class DestinationSearchField extends StatefulWidget {
  final TextEditingController controller;
  final InputDecoration decoration;
  final String? Function(String?)? validator;
  final ValueChanged<Destination>? onDestinationSelected;
  final VoidCallback? onDestinationCleared;
  final bool autofocus;

  const DestinationSearchField({
    super.key,
    required this.controller,
    required this.decoration,
    this.validator,
    this.onDestinationSelected,
    this.onDestinationCleared,
    this.autofocus = false,
  });

  @override
  State<DestinationSearchField> createState() => _DestinationSearchFieldState();
}

class _DestinationSearchFieldState extends State<DestinationSearchField> {
  final DestinationSearchService _searchService = DestinationSearchService();

  Timer? _debounce;

  List<Destination> _results = [];

  bool _isLoading = false;
  bool _hasSearched = false;

  String? _errorMessage;
  int _requestId = 0;

  void _onSearchChanged(String query) {
    widget.onDestinationCleared?.call();
    _debounce?.cancel();
    final currentRequestId = ++_requestId;

    if (query.trim().length < 2) {

      setState(() {
        _results = [];
        _isLoading = false;
        _hasSearched = false;
        _errorMessage = null;
      });

      return;
    }

    setState(() {
      _results = [];
      _isLoading = true;
      _hasSearched = false;
      _errorMessage = null;
    });

    _debounce = Timer(
      const Duration(milliseconds: 500),
      () => _searchDestinations(query, currentRequestId),
    );
  }

  Future<void> _searchDestinations(String query, int currentRequestId) async {

    try {
      final results = await _searchService.search(query);

      if (!mounted || currentRequestId != _requestId) {
        return;
      }

      setState(() {
        _results = results;
        _isLoading = false;
        _hasSearched = true;
        _errorMessage = null;
      });
    } catch (error) {
      if (!mounted || currentRequestId != _requestId) {
        return;
      }

      setState(() {
        _results = [];
        _isLoading = false;
        _hasSearched = true;
        _errorMessage = 'Unable to search destinations. Please try again.';
      });
    }
  }

  void _selectDestination(Destination destination) {
    widget.controller.text = destination.displayName;

    setState(() {
      _results = [];
      _isLoading = false;
      _hasSearched = false;
      _errorMessage = null;
    });

    _debounce?.cancel();
    _requestId++;

    FocusScope.of(context).unfocus();
    widget.onDestinationSelected?.call(destination);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: widget.controller,
          autofocus: widget.autofocus,
          decoration: widget.decoration.copyWith(
            suffixIcon: _isLoading
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF087E8B),
                      ),
                    ),
                  )
                : widget.decoration.suffixIcon,
          ),
          textCapitalization: TextCapitalization.words,
          validator: widget.validator,
          onChanged: _onSearchChanged,
        ),

        if (_results.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            constraints: const BoxConstraints(maxHeight: 260),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: const Color(0xFF087E8B).withValues(alpha: 0.15),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ListView.separated(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: _results.length,
              separatorBuilder: (context, index) =>
                  Divider(height: 1, color: Colors.grey.shade200),
              itemBuilder: (context, index) {
                final destination = _results[index];

                return ListTile(
                  dense: true,
                  leading: const Icon(
                    Icons.location_on_outlined,
                    color: Color(0xFF087E8B),
                  ),
                  title: Text(
                    destination.city,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF16425B),
                    ),
                  ),
                  subtitle: Text(
                    destination.admin1 == null
                        ? destination.country
                        : '${destination.admin1}, ${destination.country}',
                  ),
                  trailing: const Icon(
                    Icons.arrow_outward,
                    size: 17,
                    color: Color(0xFF527487),
                  ),
                  onTap: () => _selectDestination(destination),
                );
              },
            ),
          ),
        ],

        if (_hasSearched && _results.isEmpty && !_isLoading) ...[
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              _errorMessage ?? 'No destinations found. Try another city name.',
              style: TextStyle(
                fontSize: 13,
                color: _errorMessage != null
                    ? Colors.redAccent
                    : const Color(0xFF527487),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
