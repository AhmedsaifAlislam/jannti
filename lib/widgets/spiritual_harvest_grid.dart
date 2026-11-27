import 'package:flutter/material.dart';
import '../utils/number_formatter.dart';

/// ويدجت مصفوفة الغراس الفردوسية الأسبوعية
/// يعرض التزام المستخدم على مدار أيام الأسبوع مع كثافة الغراس بأسلوب أنيق.
class SpiritualHarvestGrid extends StatelessWidget {
  final Map<int, int> weeklyCounts; // weekday (1..7) -> count

  const SpiritualHarvestGrid({
    super.key,
    required this.weeklyCounts,
  });

  static const List<String> _weekdaysAr = [
    'الإثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  Color _cellColor(int count) {
    if (count == 0) return const Color(0xFF0C2417);
    if (count < 33) return const Color(0xFF1B5E34);
    if (count < 100) return const Color(0xFF2E8A4E);
    if (count < 300) return const Color(0xFF00C853);
    return const Color(0xFFFFD700);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF072417).withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFFFFD700).withValues(alpha: 0.25),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: const [
              Text(
                '🌿 مصفوفة الحصاد والذكر الأسبوعي',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFFFFD700),
                ),
              ),
              Icon(Icons.calendar_month_outlined, size: 16, color: Color(0xFFFFD700)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(7, (index) {
              final weekday = index + 1; // 1 = Mon, 7 = Sun
              final count = weeklyCounts[weekday] ?? 0;
              final isToday = DateTime.now().weekday == weekday;

              return Column(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: _cellColor(count),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isToday
                            ? const Color(0xFFFFD700)
                            : Colors.white.withValues(alpha: 0.1),
                        width: isToday ? 1.5 : 0.6,
                      ),
                      boxShadow: isToday
                          ? [
                              BoxShadow(
                                color: const Color(0xFFFFD700).withValues(alpha: 0.35),
                                blurRadius: 8,
                              ),
                            ]
                          : null,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      count > 0 ? NumberFormatter.toArabic(count) : '-',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: count > 99 ? 10 : 12,
                        fontWeight: FontWeight.bold,
                        color: count > 300 ? Colors.black : Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _weekdaysAr[index],
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 10,
                      color: isToday
                          ? const Color(0xFFFFD700)
                          : Colors.white.withValues(alpha: 0.6),
                      fontWeight: isToday ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }
}
