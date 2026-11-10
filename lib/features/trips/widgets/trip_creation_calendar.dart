import 'package:flutter/material.dart';

class TripCreationCalendar extends StatelessWidget {
  const TripCreationCalendar({
    super.key,
    required this.startDate,
    required this.endDate,
    required this.onDateSelected,
  });

  final DateTime? startDate;
  final DateTime? endDate;
  final ValueChanged<DateTime> onDateSelected;

  static const teal = Color(0xFF176873);
  static const darkTeal = Color(0xFF123F46);
  static const muted = Color(0xFF657575);

  String _monthLabel(DateTime date) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${months[date.month - 1]} ${date.year}';
  }

  bool _sameDay(DateTime first, DateTime second) =>
      first.year == second.year &&
      first.month == second.month &&
      first.day == second.day;

  Widget _month(DateTime firstDay, DateTime today) {
    final dayCount = DateUtils.getDaysInMonth(firstDay.year, firstDay.month);
    final leading = firstDay.weekday % 7;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 17, 8, 18),
          child: Center(
            child: Text(
              _monthLabel(firstDay),
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: darkTeal,
              ),
            ),
          ),
        ),
        Row(
          children: [
            for (final label in [
              'Sun',
              'Mon',
              'Tue',
              'Wed',
              'Thu',
              'Fri',
              'Sat',
            ])
              Expanded(
                child: Center(
                  child: Text(
                    label,
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        GridView.builder(
          physics: const NeverScrollableScrollPhysics(),
          shrinkWrap: true,
          itemCount: leading + dayCount,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            childAspectRatio: 1.12,
          ),
          itemBuilder: (context, index) {
            if (index < leading) return const SizedBox.shrink();

            final date = DateTime(
              firstDay.year,
              firstDay.month,
              index - leading + 1,
            );
            final isPast = date.isBefore(today);
            final isStart = startDate != null && _sameDay(date, startDate!);
            final isEnd = endDate != null && _sameDay(date, endDate!);
            final isInRange =
                startDate != null &&
                endDate != null &&
                date.isAfter(startDate!) &&
                date.isBefore(endDate!);
            final selected = isStart || isEnd;

            return InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: isPast ? null : () => onDateSelected(date),
              child: Center(
                child: Container(
                  width: 41,
                  height: 41,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected
                        ? teal
                        : isInRange
                        ? teal.withValues(alpha: 0.13)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(24),
                    border: _sameDay(date, today) && !selected
                        ? Border.all(color: teal, width: 1.2)
                        : null,
                  ),
                  child: Text(
                    '${date.day}',
                    style: TextStyle(
                      color: isPast
                          ? const Color(0xFFB8C0BD)
                          : selected
                          ? Colors.white
                          : darkTeal,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 15),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 3, 20, 28),
      itemCount: 15,
      itemBuilder: (context, index) {
        final firstDay = DateTime(today.year, today.month + index, 1);
        return _month(firstDay, today);
      },
    );
  }
}
