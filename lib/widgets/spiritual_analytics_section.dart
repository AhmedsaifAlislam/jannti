import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/reward.dart';
import '../utils/number_formatter.dart';

/// Stage 3 analytics are derived only from locally stored reward timestamps.
class SpiritualAnalyticsSection extends StatelessWidget {
  const SpiritualAnalyticsSection({super.key, required this.rewards, required this.totalDhikr, required this.totalRewards, required this.rankTitle});
  final List<Reward> rewards;
  final int totalDhikr, totalRewards;
  final String rankTitle;

  DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
  Map<DateTime,int> _activity() {
    final map=<DateTime,int>{};
    for(final r in rewards) { final d=_day(r.earnedAt.toLocal()); map[d]=(map[d]??0)+1; }
    return map;
  }
  int _current(Set<DateTime> days, DateTime today) {
    var d=_day(today);
    if(!days.contains(d)) d=d.subtract(const Duration(days:1));
    var n=0; while(days.contains(d)){n++;d=d.subtract(const Duration(days:1));} return n;
  }
  int _best(Set<DateTime> days) {
    if(days.isEmpty)return 0;
    final sorted=days.toList()..sort(); var best=1, run=1;
    for(var i=1;i<sorted.length;i++){if(sorted[i].difference(sorted[i-1]).inDays==1){run++;if(run>best)best=run;}else{run=1;}}
    return best;
  }
  @override Widget build(BuildContext context) {
    final activity=_activity(), days=activity.keys.toSet(), today=_day(DateTime.now());
    final current=_current(days,today), best=_best(days);
    final active=days.where((d)=>!d.isBefore(today.subtract(const Duration(days:83)))).length;
    final share='حصاد رحلتي في جنّتي 🌿\nإجمالي الأذكار: $totalDhikr\nالغراس: $totalRewards\nالمداومة الحالية: $current يوم\nأفضل سلسلة: $best يوم\nالرتبة: $rankTitle\nاللهم اجعلها خالصة لوجهك الكريم.';
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      const Row(children:[Icon(Icons.insights,color:Color(0xFFFFD700)),SizedBox(width:8),Text('أثر المداومة الروحانية',style:TextStyle(color:Colors.white,fontSize:20,fontWeight:FontWeight.bold))]),
      const SizedBox(height:10),
      Row(children:[
        Expanded(child:_metric('السلسلة الحالية','$current يوم',Icons.local_fire_department)),
        const SizedBox(width:8),Expanded(child:_metric('أفضل سلسلة','$best يوم',Icons.military_tech)),
        const SizedBox(width:8),Expanded(child:_metric('أيام نشطة','$active / 84',Icons.calendar_month)),
      ]),
      const SizedBox(height:12),_heatmap(activity,today),
      const SizedBox(height:12),_card(context,current,best,share),
    ]);
  }
  Widget _metric(String label,String value,IconData icon)=>Container(padding:const EdgeInsets.all(10),decoration:BoxDecoration(color:const Color(0xFF0D2818),borderRadius:BorderRadius.circular(15),border:Border.all(color:const Color(0x55FFD700))),child:Column(children:[Icon(icon,color:const Color(0xFFFFD700),size:19),const SizedBox(height:4),Text(value,style:const TextStyle(color:Colors.white,fontWeight:FontWeight.bold)),Text(label,textAlign:TextAlign.center,style:const TextStyle(color:Colors.white60,fontSize:9))]));
  Widget _heatmap(Map<DateTime,int> activity,DateTime today) {
    final start=today.subtract(const Duration(days:83)); final first=start.subtract(Duration(days:start.weekday%7));
    return Container(padding:const EdgeInsets.all(13),decoration:BoxDecoration(color:const Color(0xFF0D2818),borderRadius:BorderRadius.circular(18),border:Border.all(color:Colors.white12)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('مصفوفة المداومة · آخر 12 أسبوعًا',style:TextStyle(color:Color(0xFFFFD700),fontWeight:FontWeight.bold)),
      const SizedBox(height:10),
      SizedBox(height:92,child:GridView.count(crossAxisCount:7,crossAxisSpacing:4,mainAxisSpacing:4,physics:const NeverScrollableScrollPhysics(),children:List.generate(84,(i){
        final d=first.add(Duration(days:i)), n=activity[first.add(Duration(days:i))]??0;
        final opacity = n == 0 ? 0.10 : n < 5 ? 0.30 : n < 15 ? 0.55 : 0.90;
        return Tooltip(message:'${d.day}/${d.month}: $n ذكر',child:Container(decoration:BoxDecoration(color:const Color(0xFF55C879).withValues(alpha:opacity),borderRadius:BorderRadius.circular(3),border:d==today?Border.all(color:const Color(0xFFFFD700)):null)));
      }))),
      const Text('كل مربع يمثل يومًا؛ زيادة الإضاءة تعني غراسًا أكثر.',style:TextStyle(color:Colors.white54,fontSize:10)),
    ]));
  }
  Widget _card(BuildContext context,int current,int best,String share)=>Container(padding:const EdgeInsets.all(18),decoration:BoxDecoration(gradient:const LinearGradient(begin:Alignment.topRight,end:Alignment.bottomLeft,colors:[Color(0xFF174B32),Color(0xFF092619),Color(0xFF061A12)]),borderRadius:BorderRadius.circular(23),border:Border.all(color:const Color(0x99FFD700))),child:Column(children:[
    const Row(children:[Icon(Icons.auto_awesome,color:Color(0xFFFFD700)),SizedBox(width:7),Text('بطاقة حصاد الأثر',style:TextStyle(color:Color(0xFFFFD700),fontWeight:FontWeight.bold,fontSize:17)),Spacer(),Text('جَنَّتِي',style:TextStyle(color:Colors.white70,letterSpacing:2))]),
    const SizedBox(height:12),Text(NumberFormatter.toArabic(totalDhikr),style:const TextStyle(color:Colors.white,fontSize:34,fontWeight:FontWeight.bold)),
    const Text('ذِكرٌ أُضيف إلى رصيدك',style:TextStyle(color:Colors.white70,fontSize:12)),const Divider(color:Colors.white24,height:22),
    Row(mainAxisAlignment:MainAxisAlignment.spaceAround,children:[_stat('الغراس','$totalRewards'),_stat('السلسلة','$current يوم'),_stat('الأفضل','$best يوم')]),
    const SizedBox(height:12),const Text('اللهم اجعل هذا العمل خالصًا لوجهك الكريم',style:TextStyle(color:Color(0xFFFFE7A0),fontSize:12)),
    const SizedBox(height:12),OutlinedButton.icon(onPressed:()async{await Clipboard.setData(ClipboardData(text:share));if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تم نسخ بطاقة الحصاد للمشاركة')));},icon:const Icon(Icons.copy,size:17),label:const Text('نسخ الحصاد للمشاركة'),style:OutlinedButton.styleFrom(foregroundColor:const Color(0xFFFFD700),side:const BorderSide(color:Color(0x66FFD700)))),
  ]));
  Widget _stat(String label,String value)=>Column(children:[Text(value,style:const TextStyle(color:Colors.white,fontWeight:FontWeight.bold,fontSize:15)),Text(label,style:const TextStyle(color:Colors.white60,fontSize:10))]);
}
