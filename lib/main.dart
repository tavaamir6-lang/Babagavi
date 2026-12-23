import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

void main() => runApp(const BabaGaviApp());

class Purchase {
  final String item, unit, date, original;
  final double quantity;
  Purchase(this.item, this.quantity, this.unit, this.date, this.original);
  Map<String, dynamic> toJson() => {'item':item,'quantity':quantity,'unit':unit,'date':date,'original':original};
  factory Purchase.fromJson(Map<String,dynamic> j) => Purchase(j['item'], (j['quantity'] as num).toDouble(), j['unit'], j['date'], j['original'] ?? '');
}

class BabaGaviApp extends StatelessWidget {
  const BabaGaviApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner:false, title:'دفتر خرید بابا',
    theme:ThemeData(colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xFF176B55)),useMaterial3:true),
    home:const HomePage());
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override State<HomePage> createState()=>_HomePageState();
}

class _HomePageState extends State<HomePage> {
  final speech=stt.SpeechToText();
  final tts=FlutterTts();
  final input=TextEditingController();
  List<Purchase> purchases=[];
  bool ready=false, listening=false;
  String status='برای ثبت خرید، دکمه میکروفون را بزنید.';

  @override void initState(){super.initState();load();tts.setLanguage('fa-IR');tts.setSpeechRate(0.45);}
  Future<void> load() async {
    final p=await SharedPreferences.getInstance();
    try { purchases=(jsonDecode(p.getString('purchases')??'[]') as List).map((e)=>Purchase.fromJson(e)).toList(); } catch (_) {}
    if(mounted)setState((){});
  }
  Future<void> save() async {
    final p=await SharedPreferences.getInstance();
    await p.setString('purchases',jsonEncode(purchases.map((e)=>e.toJson()).toList()));
  }
  String normalize(String s) {
    const fa='۰۱۲۳۴۵۶۷۸۹', ar='٠١٢٣٤٥٦٧٨٩';
    for(int i=0;i<10;i++){s=s.replaceAll(fa[i],'$i').replaceAll(ar[i],'$i');}
    return s.replaceAll('ي','ی').replaceAll('ك','ک').trim();
  }
  double? numberOf(String w) {
    final n=double.tryParse(w.replaceAll(',','.')); if(n!=null)return n;
    const nums={'یک':1,'یه':1,'دو':2,'سه':3,'چهار':4,'پنج':5,'شش':6,'شیش':6,'هفت':7,'هشت':8,'نه':9,'ده':10,'یازده':11,'دوازده':12,'پانزده':15,'بیست':20,'سی':30,'چهل':40,'پنجاه':50,'صد':100};
    return nums[w]?.toDouble();
  }
  Future<void> startVoice() async {
    if(!ready){
      ready=await speech.initialize(
        onStatus:(s){if(s=='notListening'&&mounted)setState(()=>listening=false);},
        onError:(_){if(mounted)setState(()=>status='تشخیص صدا انجام نشد؛ دوباره امتحان کنید.');});
    }
    if(!ready){setState(()=>status='تشخیص گفتار روی این گوشی در دسترس نیست.');return;}
    await speech.listen(localeId:'fa_IR',listenFor:const Duration(seconds:30),pauseFor:const Duration(seconds:3),
      onResult:(r){input.text=r.recognizedWords;if(r.finalResult)register(input.text);});
    setState((){listening=true;status='دارم گوش می‌دهم… مثلاً بگویید: امروز ۳۰ کیلو پسته گرفتم.';});
  }
  Future<void> register(String spoken) async {
    final words=normalize(spoken).split(RegExp(r'\s+'));
    int index=-1; double? qty;
    for(int i=0;i<words.length;i++){final n=numberOf(words[i]);if(n!=null){index=i;qty=n;break;}}
    if(index<0||qty==null||index+1>=words.length){
      setState(()=>status='مقدار و نام جنس را واضح بگویید؛ مثلاً ۳۰ کیلو پسته خریدم.');
      await tts.speak('لطفاً مقدار و نام جنس را دوباره بگویید.');return;
    }
    String unit='کیلو'; int start=index+1;
    if(['کیلو','کیلوگرم','گرم','عدد','کیسه','جعبه','تن','لیتر'].contains(words[start])){
      unit=words[start]=='کیلوگرم'?'کیلو':words[start];start++;
    }
    const stop={'خریدم','گرفتم','خریدیم','تهیه','کردم','امروز','دیروز'};
    final itemWords=<String>[];
    for(int i=start;i<words.length;i++){if(stop.contains(words[i]))break;itemWords.add(words[i]);}
    if(itemWords.isEmpty){setState(()=>status='نام جنس مشخص نشد.');await tts.speak('نام جنس مشخص نشد.');return;}
    final item=itemWords.join(' ');
    final today=DateFormat('yyyy-MM-dd').format(DateTime.now());
    final p=Purchase(item,qty,unit,today,spoken);
    setState((){purchases.insert(0,p);status=qty.toString()+' '+unit+' '+item+' ثبت شد.';});
    await save();await tts.speak(qty.toString()+' '+unit+' '+item+' ثبت شد.');input.clear();
  }
  String fmt(double n)=>n==n.roundToDouble()?n.toInt().toString():n.toString();

  @override Widget build(BuildContext context) {
    final today=DateFormat('yyyy-MM-dd').format(DateTime.now());
    final todays=purchases.where((p)=>p.date==today).toList();
    return Directionality(textDirection:TextDirection.rtl,child:Scaffold(
      appBar:AppBar(title:const Text('دفتر خرید بابا',style:TextStyle(fontWeight:FontWeight.bold)),centerTitle:true),
      body:SafeArea(child:ListView(padding:const EdgeInsets.all(16),children:[
        Card(color:Theme.of(context).colorScheme.primaryContainer,child:Padding(padding:const EdgeInsets.all(18),child:Column(children:[
          const Icon(Icons.record_voice_over_rounded,size:42),
          const SizedBox(height:8),
          const Text('خریدت رو با صدا ثبت کن',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
          const SizedBox(height:6),
          const Text('مثلاً بگو: امروز ۳۰ کیلو پسته گرفتم',textAlign:TextAlign.center),
          const SizedBox(height:16),
          FilledButton.icon(onPressed:() async {if(listening){await speech.stop();setState(()=>listening=false);}else{await startVoice();}},
            icon:Icon(listening?Icons.stop:Icons.mic),label:Text(listening?'توقف ضبط':'شروع صحبت'),
            style:FilledButton.styleFrom(minimumSize:const Size(double.infinity,54))),
          const SizedBox(height:10),Text(status,textAlign:TextAlign.center),
        ]))),
        const SizedBox(height:14),
        TextField(controller:input,decoration:InputDecoration(labelText:'یا جمله را اینجا بنویسید',hintText:'مثلاً ۳۰ کیلو پسته خریدم',border:const OutlineInputBorder(),
          suffixIcon:IconButton(icon:const Icon(Icons.check_circle),onPressed:()=>register(input.text)))),
        const SizedBox(height:20),
        Text('خریدهای امروز ('+todays.length.toString()+')',style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
        if(todays.isEmpty)const Card(child:Padding(padding:EdgeInsets.all(18),child:Text('هنوز خریدی برای امروز ثبت نشده است.',textAlign:TextAlign.center))),
        ...todays.map((p)=>Card(child:ListTile(leading:const CircleAvatar(child:Icon(Icons.inventory_2_outlined)),
          title:Text(p.item,style:const TextStyle(fontWeight:FontWeight.bold)),subtitle:Text(p.original),
          trailing:Text(fmt(p.quantity)+' '+p.unit,style:const TextStyle(fontWeight:FontWeight.bold))))),
        const SizedBox(height:18),
        Text('همه خریدها ('+purchases.length.toString()+')',style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
        ...purchases.skip(todays.length).map((p)=>Card(child:ListTile(title:Text(p.item),subtitle:Text(p.date),trailing:Text(fmt(p.quantity)+' '+p.unit)))),
      ]))));
  }
}
