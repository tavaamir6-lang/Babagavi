import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

void main()=>runApp(const App());
String today()=>DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());
String dayKey(String value)=>value.length>=10?value.substring(0,10):value;
double numOf(String s)=>double.tryParse(s.replaceAll(',','').replaceAll('٬','').replaceAll('٫','.'))??0;
String cash(num n)=>NumberFormat.decimalPattern('fa').format(n);

class Line {
 String name,unit; double qty,price,cost;
 Line(this.name,this.qty,this.unit,this.price,this.cost);
 double get total=>qty*price;
 double get profit=>qty*(price-cost);
 Map<String,dynamic> json()=>{'name':name,'qty':qty,'unit':unit,'price':price,'cost':cost};
 Line.from(Map j):name=j['name'],qty=(j['qty'] as num).toDouble(),unit=j['unit'],price=(j['price'] as num).toDouble(),cost=(j['cost'] as num).toDouble();
}
class Inv {
 String customer,date; double discount,paid; List<Line> lines;
 Inv(this.customer,this.date,this.discount,this.paid,this.lines);
 double get total=>(lines.fold(0.0,(s,l)=>s+l.total)-discount).clamp(0,double.infinity).toDouble();
 double get profit=>lines.fold(0.0,(s,l)=>s+l.profit)-discount;
 Map<String,dynamic> json()=>{'customer':customer,'date':date,'discount':discount,'paid':paid,'lines':lines.map((e)=>e.json()).toList()};
 Inv.from(Map j):customer=j['customer'],date=j['date'],discount=(j['discount'] as num).toDouble(),paid=(j['paid'] as num).toDouble(),lines=(j['lines'] as List).map((e)=>Line.from(e)).toList();
}
class Entry {
 String person,type,note,date; double amount;
 Entry(this.person,this.type,this.note,this.date,this.amount);
 Map<String,dynamic> json()=>{'person':person,'type':type,'note':note,'date':date,'amount':amount};
 Entry.from(Map j):person=j['person'],type=j['type'],note=j['note'],date=j['date'],amount=(j['amount'] as num).toDouble();
}
class StockMove {
 String name,type,note,date; double qty;
 StockMove(this.name,this.type,this.note,this.date,this.qty);
 Map<String,dynamic> json()=>{'name':name,'type':type,'note':note,'date':date,'qty':qty};
 StockMove.from(Map j):name=j['name'],type=j['type'],note=j['note'],date=j['date'],qty=(j['qty'] as num).toDouble();
}
const navy=Color(0xff071b43),gold=Color(0xffffc94a);
class App extends StatelessWidget {const App({super.key});@override Widget build(BuildContext c)=>MaterialApp(debugShowCheckedModeBanner:false,title:'Babaei',theme:ThemeData(useMaterial3:true,scaffoldBackgroundColor:const Color(0xfff3f5fa),colorScheme:ColorScheme.fromSeed(seedColor:navy,primary:navy,secondary:gold),appBarTheme:const AppBarTheme(backgroundColor:navy,foregroundColor:Colors.white,centerTitle:true),cardTheme:CardThemeData(color:Colors.white,elevation:2,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(18))),filledButtonTheme:FilledButtonThemeData(style:FilledButton.styleFrom(backgroundColor:navy,foregroundColor:Colors.white,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(13)),padding:const EdgeInsets.symmetric(horizontal:16,vertical:13))),inputDecorationTheme:InputDecorationTheme(filled:true,fillColor:Colors.white,border:OutlineInputBorder(borderRadius:BorderRadius.circular(12),borderSide:BorderSide.none))),home:const MainPage());}
class MainPage extends StatefulWidget{const MainPage({super.key});@override State<MainPage> createState()=>_MainPageState();}
class _MainPageState extends State<MainPage>{
 final speech=stt.SpeechToText(),tts=FlutterTts(); final voice=TextEditingController();
 List<Inv> invoices=[];List<Entry> entries=[];List<String> purchases=[];List<StockMove> stockMoves=[];
 int tab=0;bool listening=false,ready=false;String message='مثلاً بگو: امروز ۳۰ کیلو پسته گرفتم';
 @override void initState(){super.initState();load();tts.setLanguage('fa-IR');}
 Future<void> load()async{final p=await SharedPreferences.getInstance();try{invoices=(jsonDecode(p.getString('invoices')??'[]') as List).map((e)=>Inv.from(e)).toList();entries=(jsonDecode(p.getString('entries')??'[]') as List).map((e)=>Entry.from(e)).toList();purchases=List<String>.from(jsonDecode(p.getString('purchases')??'[]'));stockMoves=(jsonDecode(p.getString('stockMoves')??'[]') as List).map((e)=>StockMove.from(e)).toList();}catch(_){}if(mounted)setState((){});}
 Future<void> save()async{final p=await SharedPreferences.getInstance();await p.setString('invoices',jsonEncode(invoices.map((e)=>e.json()).toList()));await p.setString('entries',jsonEncode(entries.map((e)=>e.json()).toList()));await p.setString('purchases',jsonEncode(purchases));await p.setString('stockMoves',jsonEncode(stockMoves.map((e)=>e.json()).toList()));}
 double get sales=>invoices.where((e)=>dayKey(e.date)==DateFormat('yyyy-MM-dd').format(DateTime.now())).fold(0.0,(s,e)=>s+e.total);
 double get profit=>invoices.where((e)=>dayKey(e.date)==DateFormat('yyyy-MM-dd').format(DateTime.now())).fold(0.0,(s,e)=>s+e.profit);
 double get receivable=>entries.where((e)=>e.type=='طلب').fold(0.0,(s,e)=>s+e.amount)-entries.where((e)=>e.type=='وصول طلب').fold(0.0,(s,e)=>s+e.amount);
 double get payable=>entries.where((e)=>e.type=='بدهی').fold(0.0,(s,e)=>s+e.amount)-entries.where((e)=>e.type=='پرداخت بدهی').fold(0.0,(s,e)=>s+e.amount);
 Future<void> voiceStart()async{if(!ready)ready=await speech.initialize();if(!ready){setState(()=>message='تشخیص صدای فارسی روی گوشی در دسترس نیست.');return;}await speech.listen(localeId:'fa_IR',listenFor:const Duration(seconds:30),pauseFor:const Duration(seconds:3),onResult:(r){voice.text=r.recognizedWords;if(r.finalResult)saveVoice();});setState(()=>listening=true);}
 Future<void> saveVoice()async{final s=voice.text.trim();if(s.isEmpty)return;purchases.insert(0,DateTime.now().toString().substring(0,16)+' — '+s);await save();setState((){message='گفتار ثبت شد: '+s;listening=false;});await tts.speak('خرید ثبت شد');voice.clear();}
 double stockOf(String name)=>stockMoves.where((m)=>m.name.trim().toLowerCase()==name.trim().toLowerCase()).fold(0.0,(s,m)=>s+(m.type=='ورود'?m.qty:-m.qty));
 Map<String,double> get stockSummary {final result=<String,double>{};for(final m in stockMoves){final key=m.name.trim();result[key]=(result[key]??0)+(m.type=='ورود'?m.qty:-m.qty);}return result;}
 String normalizeDigits(String s)=>s.replaceAllMapped(RegExp(r'[۰-۹٠-٩]'),(m){const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩';final x=m[0]!;final i=fa.indexOf(x);return (i>=0?i:ar.indexOf(x)).toString();});
 double? spokenNumber(String raw){
  final s=normalizeDigits(raw).replaceAll('٬','').replaceAll('٫','.');
  final direct=RegExp(r'\\d+(?:\\.\\d+)?').firstMatch(s);
  if(direct!=null)return double.tryParse(direct.group(0)!);
  const ones={'یک':1,'یه':1,'دو':2,'سه':3,'چهار':4,'پنج':5,'شش':6,'شیش':6,'هفت':7,'هشت':8,'نه':9,'ده':10,'یازده':11,'دوازده':12,'سیزده':13,'چهارده':14,'پانزده':15,'شانزده':16,'هفده':17,'هجده':18,'نوزده':19,'بیست':20,'سی':30,'چهل':40,'پنجاه':50,'شصت':60,'هفتاد':70,'هشتاد':80,'نود':90,'صد':100};
  final words=s.split(RegExp(r'[\\s،,]+')).where((x)=>x.isNotEmpty).toList();
  double total=0;for(final w in words){if(ones.containsKey(w))total+=ones[w]!;}
  return total>0?total:null;
 }
 Future<void> inventoryVoice()async{
  if(!ready)ready=await speech.initialize();
  if(!ready){setState(()=>message='تشخیص صدای فارسی روی گوشی در دسترس نیست.');return;}
  setState(()=>message='گوش می‌دهم؛ مثلاً بگو: ۳۰ کیلو پسته اضافه شد یا ۵ کیلو پسته کم شد.');
  await speech.listen(localeId:'fa_IR',listenFor:const Duration(seconds:20),pauseFor:const Duration(seconds:3),onResult:(r){
   if(r.finalResult){speech.stop();parseInventoryVoice(r.recognizedWords);}
  });
 }
 Future<void> parseInventoryVoice(String raw)async{
  final s=normalizeDigits(raw).replaceAll('ي','ی').replaceAll('ك','ک');
  final amount=spokenNumber(s);
  final lower=s.toLowerCase();
  final isAdd=RegExp(r'اضاف|وارد|خرید|گرفتم|خریدم|رسید|تحویل').hasMatch(lower);
  final isRemove=RegExp(r'کم|کسر|مصرف|خارج|برداشتم|استفاده').hasMatch(lower);
  final name=s.replaceAll(RegExp(r'\\d+(?:\\.\\d+)?'),' ')
   .replaceAll(RegExp(r'یک|یه|دو|سه|چهار|پنج|شش|شیش|هفت|هشت|نه|ده|یازده|دوازده|سیزده|چهارده|پانزده|شانزده|هفده|هجده|نوزده|بیست|سی|چهل|پنجاه|شصت|هفتاد|هشتاد|نود|صد'),' ')
   .replaceAll(RegExp(r'کیلوگرم|کیلو|گرم|عدد|تا|مقدار|موجودی|اضافه|شد|شده|کن|کردم|کرد|وارد|خرید|خریدم|گرفتم|رسید|تحویل|کم|کسر|مصرف|خارج|برداشتم|استفاده|از|به|برای'),' ')
   .replaceAll(RegExp(r'[،,.؛:]+'),' ').trim();
  if(amount==null||amount<=0||name.isEmpty||isAdd==isRemove){
   setState(()=>message='متوجه نشدم. واضح بگو: «۳۰ کیلو پسته اضافه شد» یا «۵ کیلو پسته کم شد». متن شنیده‌شده: $raw');return;
  }
  final type=isAdd?'ورود':'مصرف';
  if(type=='مصرف'&&amount>stockOf(name)){setState(()=>message='موجودی $name کافی نیست؛ موجودی فعلی: '+cash(stockOf(name))+' کیلوگرم');return;}
  final ok=await showDialog<bool>(context:context,builder:(d)=>AlertDialog(
   title:const Text('تأیید ثبت صوتی موجودی'),
   content:Text('ماده: $name\\nمقدار: '+cash(amount)+' کیلوگرم\\nعملیات: '+(isAdd?'افزایش موجودی':'کاهش موجودی')),
   actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:const Text('اصلاح / لغو')),FilledButton(onPressed:()=>Navigator.pop(d,true),child:const Text('تأیید و ثبت'))]));
  if(ok==true){stockMoves.insert(0,StockMove(name,type,'ثبت با فرمان صوتی',DateFormat('yyyy/MM/dd – HH:mm').format(DateTime.now()),amount));await save();setState(()=>message='ثبت شد: $name — '+(isAdd?'+':'−')+cash(amount)+' کیلوگرم');}
 }
 void addStockMove(String type){
  final name=TextEditingController(),qty=TextEditingController(),note=TextEditingController();
  showDialog(context:context,builder:(d)=>AlertDialog(title:Text(type=='ورود'?'افزایش موجودی مواد اولیه':'ثبت مصرف مواد اولیه'),content:Column(mainAxisSize:MainAxisSize.min,children:[
   TextField(controller:name,decoration:const InputDecoration(labelText:'نام ماده اولیه (مثلاً پسته)')),
   TextField(controller:qty,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'مقدار به کیلوگرم')),
   TextField(controller:note,decoration:const InputDecoration(labelText:'توضیحات (اختیاری)')),
  ]),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('لغو')),FilledButton(onPressed:()async{
   final n=name.text.trim(),q=numOf(qty.text);
   if(n.isEmpty||q<=0){setState(()=>message='نام ماده و مقدار بیشتر از صفر را وارد کن.');return;}
   if(type=='مصرف'&&q>stockOf(n)){setState(()=>message='موجودی کافی نیست؛ موجودی فعلی: '+cash(stockOf(n))+' کیلوگرم');return;}
   stockMoves.insert(0,StockMove(n,type,note.text.trim(),DateFormat('yyyy/MM/dd – HH:mm').format(DateTime.now()),q));
   await save();setState(()=>message=type=='ورود'?'موجودی ثبت شد':'مصرف ثبت شد و از موجودی کم شد');
   if(d.mounted)Navigator.pop(d);
  },child:const Text('ثبت'))]));
 }
 Widget inventoryPage()=>ListView(padding:const EdgeInsets.all(14),children:[
  const Text('موجودی مواد اولیه',style:TextStyle(fontSize:22,fontWeight:FontWeight.bold,color:navy)),
  Wrap(spacing:8,runSpacing:8,children:[
   FilledButton.icon(onPressed:()=>addStockMove('ورود'),icon:const Icon(Icons.add),label:const Text('افزایش موجودی')),
   FilledButton.tonalIcon(onPressed:()=>addStockMove('مصرف'),icon:const Icon(Icons.remove),label:const Text('ثبت مصرف')),
   FilledButton.tonalIcon(onPressed:inventoryVoice,icon:const Icon(Icons.mic),label:const Text('ثبت با صدا')),
  ]),
  const SizedBox(height:8),Text(message),const Divider(),
  const Text('موجودی فعلی',style:TextStyle(fontWeight:FontWeight.bold,fontSize:18)),
  if(stockSummary.isEmpty) const Text('هنوز ماده اولیه‌ای ثبت نشده است.'),
  ...stockSummary.entries.map((e)=>Card(child:ListTile(title:Text(e.key),trailing:Text(cash(e.value)+' کیلوگرم',style:const TextStyle(fontWeight:FontWeight.bold)),subtitle:Text(e.value<0?'موجودی منفی — نیازمند بررسی':'موجودی باقی‌مانده')))),
  const Divider(),const Text('تاریخچه ورود و مصرف',style:TextStyle(fontWeight:FontWeight.bold,fontSize:18,color:navy)),
  if(stockMoves.isEmpty) const Text('هنوز ورودی یا مصرفی ثبت نشده است.'),
  ...stockSummary.keys.map((name){final used=stockMoves.where((m)=>m.name==name&&m.type=='مصرف').fold(0.0,(s,m)=>s+m.qty);return Card(child:ListTile(leading:const Icon(Icons.insights,color:navy),title:Text('مجموع مصرف $name'),trailing:Text(cash(used)+' کیلو',style:const TextStyle(color:Colors.deepOrange,fontWeight:FontWeight.bold))));}),
  ...stockMoves.map((m)=>Card(child:ListTile(leading:Icon(m.type=='ورود'?Icons.add_circle_outline:Icons.remove_circle_outline),title:Text(m.name+' — '+m.type),subtitle:Text(m.date+(m.note.isEmpty?'':' • '+m.note)),trailing:Text((m.type=='ورود'?'+':'−')+cash(m.qty)+' کیلو')))),
 ]);
 void addEntry(String type){final p=TextEditingController(),a=TextEditingController(),n=TextEditingController();showDialog(context:context,builder:(d)=>AlertDialog(title:Text('ثبت '+type),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:p,decoration:const InputDecoration(labelText:'نام شخص')),TextField(controller:a,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'مبلغ تومان')),TextField(controller:n,decoration:const InputDecoration(labelText:'توضیحات'))]),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('لغو')),FilledButton(onPressed:()async{if(numOf(a.text)<=0)return;entries.insert(0,Entry(p.text,type,n.text,today(),numOf(a.text)));await save();setState((){});if(d.mounted)Navigator.pop(d);},child:const Text('ثبت'))]));}
 void newInvoice(){
  final customer=TextEditingController(),name=TextEditingController(),
    cartons=TextEditingController(text:'1'),kgPerCarton=TextEditingController(text:'5'),
    pricePerKg=TextEditingController(),costPerKg=TextEditingController(),
    discountPercent=TextEditingController(text:'0'),paid=TextEditingController(text:'0');
  final lines=<Line>[];
  double subtotal()=>lines.fold(0.0,(s,l)=>s+l.total);
  double percent()=>numOf(discountPercent.text).clamp(0,100).toDouble();
  double discountAmount()=>subtotal()*percent()/100;
  showDialog(context:context,builder:(d)=>StatefulBuilder(builder:(d,refresh)=>AlertDialog(
   title:const Text('فاکتور جدید'),
   content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
    TextField(controller:customer,decoration:const InputDecoration(labelText:'نام مشتری')),
    const Divider(),
    TextField(controller:name,decoration:const InputDecoration(labelText:'نوع بستنی / نام جنس')),
    Row(children:[
     Expanded(child:TextField(controller:cartons,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'تعداد کارتن'))),
     const SizedBox(width:8),
     Expanded(child:TextField(controller:kgPerCarton,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'کیلو در هر کارتن'))),
    ]),
    TextField(controller:pricePerKg,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'قیمت فروش هر کیلو (تومان)')),
    TextField(controller:costPerKg,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'قیمت خرید هر کیلو (برای محاسبه سود)')),
    FilledButton.tonal(onPressed:(){
     final count=numOf(cartons.text),kg=numOf(kgPerCarton.text),price=numOf(pricePerKg.text),cost=numOf(costPerKg.text);
     if(name.text.trim().isEmpty||count<=0||kg<=0||price<=0)return;
     final totalKg=count*kg;
     lines.add(Line('\${name.text.trim()} (\${cash(count)} کارتن)',totalKg,'کیلوگرم',price,cost));
     name.clear();cartons.text='1';kgPerCarton.text='5';pricePerKg.clear();costPerKg.clear();
     refresh((){});
    },child:const Text('افزودن جنس به فاکتور')),
    if(lines.isNotEmpty)...[
     const Divider(),
     const Align(alignment:Alignment.centerRight,child:Text('اقلام فاکتور',style:TextStyle(fontWeight:FontWeight.bold))),
     ...lines.map((l)=>ListTile(
      contentPadding:EdgeInsets.zero,
      title:Text(l.name),
      subtitle:Text('\${cash(l.qty)} کیلو × \${cash(l.price)} تومان'),
      trailing:Text('\${cash(l.total)} تومان'),
     )),
    ],
    const Divider(),
    Text('جمع کل قبل از تخفیف: \${cash(subtotal())} تومان'),
    TextField(controller:discountPercent,keyboardType:TextInputType.number,
     decoration:const InputDecoration(labelText:'درصد تخفیف (مثلاً ۲۰)'),
     onChanged:(_)=>refresh((){})),
    Text('مبلغ تخفیف: \${cash(discountAmount())} تومان'),
    Text('مبلغ نهایی: \${cash((subtotal()-discountAmount()).clamp(0,double.infinity))} تومان',
     style:const TextStyle(fontWeight:FontWeight.bold,fontSize:17)),
    TextField(controller:paid,keyboardType:TextInputType.number,
     decoration:const InputDecoration(labelText:'مبلغ دریافتی (تومان)')),
   ])),
   actions:[
    TextButton(onPressed:()=>Navigator.pop(d),child:const Text('لغو')),
    FilledButton(onPressed:()async{
     if(lines.isEmpty){return;}
     if(percent()>100||percent()<0)return;
     final inv=Inv(customer.text.trim().isEmpty?'مشتری نقدی':customer.text.trim(),
      today(),discountAmount(),numOf(paid.text),List.of(lines));
     invoices.insert(0,inv);
     if(inv.total>inv.paid)entries.insert(0,Entry(inv.customer,'طلب','مانده فاکتور',today(),inv.total-inv.paid));
     await save();setState((){});if(d.mounted)Navigator.pop(d);
    },child:const Text('ثبت فاکتور')),
   ],
  )));
 }
 Widget stat(String label,double amount)=>Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(label),Text(cash(amount)+' تومان',style:const TextStyle(fontWeight:FontWeight.bold,fontSize:17))])));
 Widget home()=>ListView(padding:const EdgeInsets.all(14),children:[const Text('Babaei',style:TextStyle(fontSize:28,fontWeight:FontWeight.w900,color:navy)),const Text('مدیریت هوشمند بستنی فروشی بابایی',style:TextStyle(color:Colors.black54)),const SizedBox(height:10),const Text('خلاصه حساب امروز',style:TextStyle(fontSize:22,fontWeight:FontWeight.bold,color:navy)),stat('فروش امروز',sales),stat('سود ناخالص امروز',profit),stat('طلب باقی‌مانده',receivable),stat('بدهی باقی‌مانده',payable),FilledButton.icon(onPressed:newInvoice,icon:const Icon(Icons.receipt),label:const Text('فاکتور جدید')),...invoices.take(5).map((i)=>ListTile(title:Text(i.customer),subtitle:Text(i.date),trailing:Text(cash(i.total)+' تومان')))]);
 Widget voicePage()=>ListView(padding:const EdgeInsets.all(14),children:[const Text('ثبت خرید با صدا',style:TextStyle(fontSize:22,fontWeight:FontWeight.bold)),Text(message),FilledButton.icon(onPressed:()async{if(listening){await speech.stop();setState(()=>listening=false);}else{await voiceStart();}},icon:const Icon(Icons.mic),label:Text(listening?'توقف':'شروع صحبت')),TextField(controller:voice,decoration:InputDecoration(labelText:'یا جمله را تایپ کن',suffixIcon:IconButton(onPressed:saveVoice,icon:const Icon(Icons.check)))),...purchases.map((p)=>Card(child:ListTile(title:Text(p))))]);
 Widget invoicePage()=>ListView(padding:const EdgeInsets.all(14),children:[FilledButton.icon(onPressed:newInvoice,icon:const Icon(Icons.add),label:const Text('ثبت فاکتور')),...invoices.map((i)=>Card(child:ExpansionTile(title:Text(i.customer),subtitle:Text(i.date+' — '+cash(i.total)+' تومان'),children:[...i.lines.map((l)=>ListTile(title:Text(l.name),trailing:Text(cash(l.total)))),ListTile(title:const Text('سود ناخالص'),trailing:Text(cash(i.profit)+' تومان')),ListTile(title:const Text('دریافتی'),trailing:Text(cash(i.paid)+' تومان'))])))]);
 Widget accountPage()=>ListView(padding:const EdgeInsets.all(14),children:[Wrap(spacing:8,runSpacing:8,children:[FilledButton.tonal(onPressed:()=>addEntry('طلب'),child:const Text('ثبت طلب')),FilledButton.tonal(onPressed:()=>addEntry('بدهی'),child:const Text('ثبت بدهی')),OutlinedButton(onPressed:()=>addEntry('وصول طلب'),child:const Text('وصول طلب')),OutlinedButton(onPressed:()=>addEntry('پرداخت بدهی'),child:const Text('پرداخت بدهی'))]),Text('طلب مانده: '+cash(receivable)+' تومان'),Text('بدهی مانده: '+cash(payable)+' تومان'),...entries.map((e)=>Card(child:ListTile(title:Text(e.person+' — '+e.type),subtitle:Text(e.note+' • '+e.date),trailing:Text(cash(e.amount)+' تومان'))))]);
 @override Widget build(BuildContext c){final pages=[home(),voicePage(),invoicePage(),accountPage(),inventoryPage(),const Calculator()];return Directionality(textDirection:ui.TextDirection.rtl,child:Scaffold(appBar:AppBar(title:const Text('Babaei | بستنی فروشی بابایی'),centerTitle:true),body:SafeArea(child:pages[tab]),bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:(i)=>setState(()=>tab=i),destinations:const [NavigationDestination(icon:Icon(Icons.home),label:'خانه'),NavigationDestination(icon:Icon(Icons.mic),label:'خرید صوتی'),NavigationDestination(icon:Icon(Icons.receipt_long),label:'فاکتور'),NavigationDestination(icon:Icon(Icons.account_balance_wallet),label:'حساب‌ها'),NavigationDestination(icon:Icon(Icons.inventory_2),label:'موجودی'),NavigationDestination(icon:Icon(Icons.calculate),label:'ماشین‌حساب')])));}
}
class Calculator extends StatefulWidget{const Calculator({super.key});@override State<Calculator> createState()=>_CalculatorState();}
class _CalculatorState extends State<Calculator>{final a=TextEditingController(),b=TextEditingController();String op='+',result='0';void calculate(){final x=numOf(a.text),y=numOf(b.text);double? z;if(op=='+')z=x+y;if(op=='−')z=x-y;if(op=='×')z=x*y;if(op=='÷'&&y!=0)z=x/y;setState(()=>result=z==null?'تقسیم بر صفر ممکن نیست':cash(z));}@override Widget build(BuildContext c)=>ListView(padding:const EdgeInsets.all(18),children:[const Text('ماشین‌حساب',style:TextStyle(fontSize:22,fontWeight:FontWeight.bold)),TextField(controller:a,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'عدد اول')),Wrap(spacing:8,children:['+','−','×','÷'].map((s)=>ChoiceChip(label:Text(s),selected:op==s,onSelected:(_)=>setState(()=>op=s))).toList()),TextField(controller:b,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'عدد دوم')),FilledButton(onPressed:calculate,child:const Text('محاسبه')),const SizedBox(height:18),Text('نتیجه: '+result,style:const TextStyle(fontSize:22,fontWeight:FontWeight.bold))]);}
