import 'dart:convert';
import 'package:http/http.dart' as http;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:intl/intl.dart';
import 'dart:typed_data';
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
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
class Payment {
 String date,note; double amount;
 Payment(this.date,this.amount,[this.note='']);
 Map<String,dynamic> json()=>{'date':date,'amount':amount,'note':note};
 Payment.from(Map j):date=j['date']??'',amount=(j['amount'] as num).toDouble(),note=j['note']??'';
}
class Inv {
 String customer,date,discountMode; double discount,discountPercent,legacyPaid; List<Line> lines; List<Payment> payments;
 Inv(this.customer,this.date,this.discount,this.discountPercent,this.discountMode,this.lines,this.payments):legacyPaid=0;
 double get total=>(lines.fold(0.0,(s,l)=>s+l.total)-discount).clamp(0,double.infinity).toDouble();
 double get paid=>payments.fold(legacyPaid,(s,p)=>s+p.amount);
 double get remaining=>(total-paid).clamp(0,double.infinity).toDouble();
 double get profit=>lines.fold(0.0,(s,l)=>s+l.profit)-discount;
 Map<String,dynamic> json()=>{'customer':customer,'date':date,'discount':discount,'discountPercent':discountPercent,'discountMode':discountMode,'paid':paid,'payments':payments.map((e)=>e.json()).toList(),'lines':lines.map((e)=>e.json()).toList()};
 Inv.from(Map j):customer=j['customer'],date=j['date'],discount=(j['discount'] as num?)?.toDouble()??0,discountPercent=(j['discountPercent'] as num?)?.toDouble()??0,discountMode=j['discountMode']??'مبلغی',legacyPaid=j['payments']==null?((j['paid'] as num?)?.toDouble()??0):0,payments=(j['payments'] as List? ?? []).map((e)=>Payment.from(e)).toList(),lines=(j['lines'] as List).map((e)=>Line.from(e)).toList();
}
class Entry {
 String person,type,note,date; double amount;
 Entry(this.person,this.type,this.note,this.date,this.amount);
 Map<String,dynamic> json()=>{'person':person,'type':type,'note':note,'date':date,'amount':amount};
 Entry.from(Map j):person=j['person'],type=j['type'],note=j['note'],date=j['date'],amount=(j['amount'] as num).toDouble();
}
class Expense {
 String category,note,date; double amount;
 Expense(this.category,this.note,this.date,this.amount);
 Map<String,dynamic> json()=>{'category':category,'note':note,'date':date,'amount':amount};
 Expense.from(Map j):category=j['category']??'سایر',note=j['note']??'',date=j['date']??'',amount=(j['amount'] as num).toDouble();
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
 List<Inv> invoices=[];List<Entry> entries=[];List<String> purchases=[];List<StockMove> stockMoves=[];List<Expense> expenses=[];Map<String,double> stockMinimums={};Map<String,Map<String,double>> productCatalog={};
 int tab=0;bool listening=false,ready=false,aiBusy=false;String aiEndpoint='',aiAccessCode='';final List<Map<String,String>> aiMessages=[];final TextEditingController aiInput=TextEditingController();String selectedReportMonth=DateFormat('yyyy-MM').format(DateTime.now());String message='مثلاً بگو: امروز ۲۰ کیلو موز و ۱۵ کیلو شکلات مصرف شد';
 @override void initState(){super.initState();load();tts.setLanguage('fa-IR');}
 Future<void> load()async{final p=await SharedPreferences.getInstance();try{invoices=(jsonDecode(p.getString('invoices')??'[]') as List).map((e)=>Inv.from(e)).toList();entries=(jsonDecode(p.getString('entries')??'[]') as List).map((e)=>Entry.from(e)).toList();purchases=List<String>.from(jsonDecode(p.getString('purchases')??'[]'));aiEndpoint=p.getString('aiEndpoint')??'';aiAccessCode=p.getString('aiAccessCode')??'';aiMessages.addAll((jsonDecode(p.getString('aiMessages')??'[]') as List).map((e)=>Map<String,String>.from(e)));stockMoves=(jsonDecode(p.getString('stockMoves')??'[]') as List).map((e)=>StockMove.from(e)).toList();expenses=(jsonDecode(p.getString('expenses')??'[]') as List).map((e)=>Expense.from(e)).toList();stockMinimums=Map<String,double>.from((jsonDecode(p.getString('stockMinimums')??'{}') as Map).map((k,v)=>MapEntry(k,(v as num).toDouble())));productCatalog=Map<String,Map<String,double>>.from((jsonDecode(p.getString('productCatalog')??'{}') as Map).map((k,v)=>MapEntry(k,Map<String,double>.from((v as Map).map((a,b)=>MapEntry(a,(b as num).toDouble()))))));}catch(_){}if(mounted)setState((){});}
 Future<void> save()async{final p=await SharedPreferences.getInstance();await p.setString('invoices',jsonEncode(invoices.map((e)=>e.json()).toList()));await p.setString('entries',jsonEncode(entries.map((e)=>e.json()).toList()));await p.setString('purchases',jsonEncode(purchases));await p.setString('aiEndpoint',aiEndpoint);await p.setString('aiAccessCode',aiAccessCode);await p.setString('aiMessages',jsonEncode(aiMessages));await p.setString('stockMoves',jsonEncode(stockMoves.map((e)=>e.json()).toList()));await p.setString('expenses',jsonEncode(expenses.map((e)=>e.json()).toList()));await p.setString('stockMinimums',jsonEncode(stockMinimums));await p.setString('productCatalog',jsonEncode(productCatalog));}
 double get expenseTotal=>expenses.fold(0.0,(s,e)=>s+e.amount);
 double get sales=>invoices.where((e)=>dayKey(e.date)==DateFormat('yyyy-MM-dd').format(DateTime.now())).fold(0.0,(s,e)=>s+e.total);
 double get profit=>invoices.where((e)=>dayKey(e.date)==DateFormat('yyyy-MM-dd').format(DateTime.now())).fold(0.0,(s,e)=>s+e.profit);
 double get receivable=>invoices.fold(0.0,(s,i)=>s+i.remaining)+entries.where((e)=>e.type=='طلب'&&e.note!='مانده فاکتور').fold(0.0,(s,e)=>s+e.amount)-entries.where((e)=>e.type=='وصول طلب').fold(0.0,(s,e)=>s+e.amount);
 double get payable=>entries.where((e)=>e.type=='بدهی').fold(0.0,(s,e)=>s+e.amount)-entries.where((e)=>e.type=='پرداخت بدهی').fold(0.0,(s,e)=>s+e.amount);
 Future<void> voiceStart()async{if(!ready)ready=await speech.initialize();if(!ready){setState(()=>message='تشخیص صدای فارسی روی گوشی در دسترس نیست.');return;}await speech.listen(localeId:'fa_IR',listenFor:const Duration(seconds:30),pauseFor:const Duration(seconds:3),onResult:(r){voice.text=r.recognizedWords;if(r.finalResult)saveVoice();});setState(()=>listening=true);}
 Future<void> saveVoice()async{final s=voice.text.trim();if(s.isEmpty)return;purchases.insert(0,DateTime.now().toString().substring(0,16)+' — '+s);await save();setState((){message='گفتار ثبت شد: '+s;listening=false;});await tts.speak('خرید ثبت شد');voice.clear();}
 double stockOf(String name)=>stockMoves.where((m)=>m.name.trim().toLowerCase()==name.trim().toLowerCase()).fold(0.0,(s,m)=>s+(m.type=='ورود'?m.qty:-m.qty));
 Map<String,double> get stockSummary {final result=<String,double>{};for(final m in stockMoves){final key=m.name.trim();result[key]=(result[key]??0)+(m.type=='ورود'?m.qty:-m.qty);}return result;}
 String normalizeDigits(String s)=>s.replaceAllMapped(RegExp(r'[۰-۹٠-٩]'),(m){const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩';final x=m[0]!;final i=fa.indexOf(x);return (i>=0?i:ar.indexOf(x)).toString();});
 double? spokenNumber(String raw){
  final s=normalizeDigits(raw).replaceAll('٬','').replaceAll('٫','.');
  final direct=RegExp(r'\d+(?:\.\d+)?').firstMatch(s);
  if(direct!=null)return double.tryParse(direct.group(0)!);
  const ones={'یک':1,'یه':1,'دو':2,'سه':3,'چهار':4,'پنج':5,'شش':6,'شیش':6,'هفت':7,'هشت':8,'نه':9,'ده':10,'یازده':11,'دوازده':12,'سیزده':13,'چهارده':14,'پانزده':15,'شانزده':16,'هفده':17,'هجده':18,'نوزده':19,'بیست':20,'سی':30,'چهل':40,'پنجاه':50,'شصت':60,'هفتاد':70,'هشتاد':80,'نود':90,'صد':100};
  final words=s.split(RegExp(r'[\s،,]+')).where((x)=>x.isNotEmpty).toList();
  double total=0;for(final w in words){if(ones.containsKey(w))total+=ones[w]!;}
  return total>0?total:null;
 }

 Future<void> inventoryVoice()async{
  if(!ready)ready=await speech.initialize();
  if(!ready){setState(()=>message='تشخیص صدای فارسی روی گوشی در دسترس نیست.');return;}
  setState(()=>message='گوش می‌دهم؛ مثال: امروز ۲۰ کیلو موز و ۱۵ کیلو شکلات مصرف شد.');
  await speech.listen(localeId:'fa_IR',listenFor:const Duration(seconds:30),pauseFor:const Duration(seconds:4),onResult:(r){
   if(r.finalResult){speech.stop();parseDailyConsumptionVoice(r.recognizedWords);}
  });
 }
 Future<void> parseDailyConsumptionVoice(String raw)async{
  final normalized=normalizeDigits(raw).replaceAll('ي','ی').replaceAll('ك','ک').replaceAll('٫','.').trim();
  const numberWords='یک|یه|دو|سه|چهار|پنج|شش|شیش|هفت|هشت|نه|ده|یازده|دوازده|سیزده|چهارده|پانزده|شانزده|هفده|هجده|نوزده|بیست|سی|چهل|پنجاه|شصت|هفتاد|هشتاد|نود|صد';
  final numberPattern='(?:\\d+(?:\\.\\d+)?|$numberWords)';
  final splitPattern=RegExp('[،,؛]+| و (?=$numberPattern\\s*(?:کیلوگرم|کیلو|گرم))');
  final chunks=normalized.split(splitPattern).where((x)=>x.trim().isNotEmpty).toList();
  final parsed=<MapEntry<String,double>>[];
  for(final chunkRaw in chunks){
   final chunk=chunkRaw.trim().replaceFirst(RegExp(r'^(?:امروز|دیروز|امروز صبح|امروز عصر)\s*'),'');
   final match=RegExp('($numberPattern)\\s*(?:کیلوگرم|کیلو|گرم)?\\s*(?:بستنی)?\\s*(.+)').firstMatch(chunk);
   if(match==null)continue;
   final numberText=match.group(1)!;
   double? amount=double.tryParse(numberText);
   if(amount==null)amount=spokenNumber(numberText);
   if(amount==null||amount<=0)continue;
   var name=match.group(2)!.trim();
   name=name.replaceAll(RegExp(r'^(?:بستنی|از|مقدار)\s*'),'')
    .replaceAll(RegExp(r'\s*(?:مصرف شد|مصرف شده|مصرف کردیم|مصرف کرد|استفاده شد|استفاده کردیم|کم شد|کم کردیم|تمام شد|بود)\s*$'),'')
    .replaceAll(RegExp(r'\s+و$'),'').trim();
   if(name.isEmpty)continue;
   final index=parsed.indexWhere((item)=>item.key.toLowerCase()==name.toLowerCase());
   if(index>=0){parsed[index]=MapEntry(parsed[index].key,parsed[index].value+amount);}
   else{parsed.add(MapEntry(name,amount));}
  }
  if(parsed.isEmpty){
   setState(()=>message='مقدارها را تشخیص ندادم. مثال: «امروز ۲۰ کیلو موز، ۱۵ کیلو شکلات و ۱۰ کیلو انبه مصرف شد.» متن شنیده‌شده: $raw');
   return;
  }
  final total=parsed.fold<double>(0,(sum,item)=>sum+item.value);
  final lines=parsed.map((item)=>'${item.key}: ${cash(item.value)} کیلوگرم').join('\n');
  final ok=await showDialog<bool>(context:context,builder:(d)=>AlertDialog(
   title:const Text('تأیید مصرف روزانه'),
   content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text('متن تشخیص‌داده‌شده:\n$raw'),
    const SizedBox(height:10),Text(lines),const Divider(),
    Text('جمع مصرف: ${cash(total)} کیلوگرم',style:const TextStyle(fontWeight:FontWeight.bold)),
    const SizedBox(height:6),const Text('اگر نام یا مقدار اشتباه است، لغو کن و دوباره ویس بگیر.'),
   ]),
   actions:[
    TextButton(onPressed:()=>Navigator.pop(d,false),child:const Text('اصلاح / لغو')),
    FilledButton(onPressed:()=>Navigator.pop(d,true),child:const Text('تأیید و ثبت مصرف')),
   ],
  ));
  if(ok==true){
   final date=DateFormat('yyyy/MM/dd – HH:mm').format(DateTime.now());
   for(final item in parsed){stockMoves.insert(0,StockMove(item.key,'مصرف','مصرف روزانه با ویس',date,item.value));}
   await save();
   setState(()=>message='مصرف روزانه ثبت شد؛ ${parsed.length} قلم، جمعاً ${cash(total)} کیلوگرم.');
   await tts.speak('مصرف روزانه ثبت شد');
  }
 }

 String aiContext(){
  final stock=stockSummary.entries.map((e)=>'${e.key}: ${cash(e.value)} کیلو').join('\n');
  final customerTotals=<String,double>{};
  for(final inv in invoices){customerTotals[inv.customer]=(customerTotals[inv.customer]??0)+inv.remaining;}
  final debts=customerTotals.entries.map((e)=>'${e.key}: ${cash(e.value)} تومان مانده').join('\n');
  final recent=invoices.take(30).map((i)=>'${i.customer} | تاریخ ${i.date} | کل ${cash(i.total)} | پرداخت ${cash(i.paid)} | مانده ${cash(i.remaining)}').join('\n');
  final todayKey=DateFormat('yyyy/MM/dd').format(DateTime.now());
  final usedToday=stockMoves.where((m)=>m.type=='مصرف'&&m.date.startsWith(todayKey)).map((m)=>'${m.name}: ${cash(m.qty)} کیلو').join('\n');
  return 'هزینه‌های ثبت‌شده: ${cash(expenseTotal)} تومان\nموجودی فعلی:\n$stock\nمصرف امروز:\n$usedToday\nمانده مشتریان:\n$debts\nفاکتورهای اخیر:\n$recent\nفروش امروز: ${cash(sales)} تومان\nطلب کل: ${cash(receivable)} تومان\nبدهی کل: ${cash(payable)} تومان';
 }
 Future<void> sendAiMessage([String? supplied])async{
  final text=(supplied??aiInput.text).trim();
  if(text.isEmpty||aiBusy)return;
  if(aiEndpoint.isEmpty||aiAccessCode.isEmpty){await aiSettings();if(aiEndpoint.isEmpty||aiAccessCode.isEmpty)return;}
  setState((){aiBusy=true;aiMessages.add({'role':'user','text':text});aiInput.clear();});
  await save();
  try{
   final uri=Uri.parse(aiEndpoint.trim());
   final response=await http.post(uri,headers:{'Content-Type':'application/json','X-App-Code':aiAccessCode},body:jsonEncode({'message':text,'context':aiContext()})).timeout(const Duration(seconds:45));
   final data=jsonDecode(response.body) as Map<String,dynamic>;
   if(response.statusCode<200||response.statusCode>=300)throw Exception(data['error']??'خطای سرور');
   final answer=(data['answer']??'پاسخی دریافت نشد.').toString();
   if(!mounted)return;
   setState(()=>aiMessages.add({'role':'assistant','text':answer}));
   await save();
   await tts.speak(answer);
  }catch(e){
   if(mounted)setState(()=>aiMessages.add({'role':'assistant','text':'ارتباط برقرار نشد: $e'}));
  }finally{if(mounted)setState(()=>aiBusy=false);}
 }
 Future<void> aiSettings()async{
  final endpoint=TextEditingController(text:aiEndpoint),code=TextEditingController(text:aiAccessCode);
  await showDialog(context:context,builder:(d)=>AlertDialog(
   title:const Text('تنظیم اتصال دستیار'),
   content:Column(mainAxisSize:MainAxisSize.min,children:[
    TextField(controller:endpoint,decoration:const InputDecoration(labelText:'آدرس Worker (HTTPS)')),
    TextField(controller:code,obscureText:true,decoration:const InputDecoration(labelText:'کد دسترسی اپ')),
   ]),
   actions:[
    TextButton(onPressed:()=>Navigator.pop(d),child:const Text('لغو')),
    FilledButton(onPressed:()async{aiEndpoint=endpoint.text.trim();aiAccessCode=code.text.trim();await save();if(mounted)setState((){});if(d.mounted)Navigator.pop(d);},child:const Text('ذخیره')),
   ],
  ));
 }
 Future<void> aiVoice()async{
  if(!ready)ready=await speech.initialize();
  if(!ready){setState(()=>message='تشخیص صدای فارسی روی گوشی در دسترس نیست.');return;}
  setState(()=>message='در حال گوش دادن به سؤال شما...');
  await speech.listen(localeId:'fa_IR',listenFor:const Duration(seconds:30),pauseFor:const Duration(seconds:3),onResult:(r){
   if(r.finalResult){speech.stop();sendAiMessage(r.recognizedWords);}
  });
 }
 Widget aiPage()=>Column(children:[
  Padding(padding:const EdgeInsets.fromLTRB(12,8,12,4),child:Row(children:[
   const Expanded(child:Text('دستیار هوشمند بابایی',style:TextStyle(fontSize:21,fontWeight:FontWeight.bold,color:navy))),
   IconButton(onPressed:aiSettings,icon:const Icon(Icons.settings),tooltip:'تنظیم اتصال'),
   IconButton(onPressed:()=>setState(()=>aiMessages.clear()),icon:const Icon(Icons.delete_outline),tooltip:'پاک کردن گفتگو'),
  ])),
  Expanded(child:aiMessages.isEmpty?const Center(child:Text('سلام! درباره فروش، موجودی، مصرف و بدهی مشتریان سؤال بپرس.')):ListView.builder(reverse:true,padding:const EdgeInsets.all(12),itemCount:aiMessages.length,itemBuilder:(c,index){
   final m=aiMessages[aiMessages.length-1-index],user=m['role']=='user';
   return Align(alignment:user?Alignment.centerLeft:Alignment.centerRight,child:Container(margin:const EdgeInsets.symmetric(vertical:5),padding:const EdgeInsets.all(12),constraints:const BoxConstraints(maxWidth:320),decoration:BoxDecoration(color:user?const Color(0xffe2e8f0):Colors.white,borderRadius:BorderRadius.circular(14)),child:Text(m['text']??'')));
  })),
  if(aiBusy)const Padding(padding:EdgeInsets.all(6),child:LinearProgressIndicator()),
  SafeArea(top:false,child:Padding(padding:const EdgeInsets.all(8),child:Row(children:[
   IconButton.filled(onPressed:aiBusy?null:aiVoice,icon:const Icon(Icons.mic),tooltip:'پرسش صوتی'),
   const SizedBox(width:6),
   Expanded(child:TextField(controller:aiInput,minLines:1,maxLines:4,decoration:const InputDecoration(hintText:'مثلاً متین چقدر بدهکار است؟'))),
   IconButton.filled(onPressed:aiBusy?null:()=>sendAiMessage(),icon:const Icon(Icons.send)),
  ]))),
 ]);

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
 void setStockMinimum(String name){final controller=TextEditingController(text:(stockMinimums[name]??0).toStringAsFixed(0));showDialog(context:context,builder:(d)=>AlertDialog(title:Text('حد هشدار $name'),content:TextField(controller:controller,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'وقتی موجودی به این مقدار رسید هشدار بده (کیلوگرم)')),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('لغو')),FilledButton(onPressed:()async{final v=numOf(controller.text);if(v<0)return;stockMinimums[name]=v;await save();setState((){});if(d.mounted)Navigator.pop(d);},child:const Text('ذخیره'))]));}
 void addExpense(){final amount=TextEditingController(),note=TextEditingController();String category='مواد اولیه';const categories=['مواد اولیه','اجاره','حقوق','حمل‌ونقل','قبوض','تعمیرات','بسته‌بندی','سایر'];showDialog(context:context,builder:(d)=>StatefulBuilder(builder:(d,refresh)=>AlertDialog(title:const Text('ثبت هزینه جدید'),content:Column(mainAxisSize:MainAxisSize.min,children:[DropdownButtonFormField<String>(value:category,decoration:const InputDecoration(labelText:'دسته‌بندی'),items:categories.map((x)=>DropdownMenuItem(value:x,child:Text(x))).toList(),onChanged:(v){if(v!=null)refresh(()=>category=v);}),TextField(controller:amount,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'مبلغ هزینه (تومان)')),TextField(controller:note,decoration:const InputDecoration(labelText:'شرح هزینه'))]),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('لغو')),FilledButton(onPressed:()async{final value=numOf(amount.text);if(value<=0)return;expenses.insert(0,Expense(category,note.text.trim(),today(),value));await save();setState(()=>message='هزینه ثبت شد.');if(d.mounted)Navigator.pop(d);},child:const Text('ثبت هزینه'))])));}
 Widget expensePage()=>ListView(padding:const EdgeInsets.all(14),children:[const Text('هزینه‌های کسب‌وکار',style:TextStyle(fontSize:22,fontWeight:FontWeight.bold,color:navy)),stat('مجموع هزینه‌های ثبت‌شده',expenseTotal),FilledButton.icon(onPressed:addExpense,icon:const Icon(Icons.add),label:const Text('ثبت هزینه جدید')),const SizedBox(height:8),...expenses.map((e)=>Card(child:ListTile(leading:const Icon(Icons.payments_outlined),title:Text(e.category),subtitle:Text(e.date+(e.note.isEmpty?'':' • '+e.note)),trailing:Text(cash(e.amount)+' تومان'))))]);
 Widget inventoryPage()=>ListView(padding:const EdgeInsets.all(14),children:[
  const Text('موجودی و مصرف روزانه بستنی',style:TextStyle(fontSize:22,fontWeight:FontWeight.bold,color:navy)),
  Wrap(spacing:8,runSpacing:8,children:[
   FilledButton.icon(onPressed:()=>addStockMove('ورود'),icon:const Icon(Icons.add),label:const Text('افزایش موجودی')),
   FilledButton.tonalIcon(onPressed:()=>addStockMove('مصرف'),icon:const Icon(Icons.remove),label:const Text('ثبت مصرف')),
   FilledButton.tonalIcon(onPressed:inventoryVoice,icon:const Icon(Icons.mic),label:const Text('ثبت مصرف روزانه با ویس')),
  ]),
  const SizedBox(height:8),Text(message),const Divider(),
  const Text('موجودی فعلی',style:TextStyle(fontWeight:FontWeight.bold,fontSize:18)),
  if(stockSummary.isEmpty) const Text('هنوز ماده اولیه‌ای ثبت نشده است.'),
  ...stockSummary.entries.map((e)=>Card(child:ListTile(title:Text(e.key),trailing:Text(cash(e.value)+' کیلوگرم',style:TextStyle(fontWeight:FontWeight.bold,color:e.value<= (stockMinimums[e.key]??-1)?Colors.red:navy)),subtitle:Text(e.value<0?'موجودی منفی — نیازمند بررسی':(stockMinimums[e.key]??0)>0&&e.value<=stockMinimums[e.key]!?'هشدار: موجودی به حد سفارش رسیده':'حد هشدار: ${cash(stockMinimums[e.key]??0)} کیلوگرم'),onTap:()=>setStockMinimum(e.key)))),
  const Divider(),
  const Text('گزارش مصرف امروز',style:TextStyle(fontWeight:FontWeight.bold,fontSize:18,color:navy)),
  ...stockSummary.keys.map((name){
   final todayKey=DateFormat('yyyy/MM/dd').format(DateTime.now());
   final used=stockMoves.where((m)=>m.name==name&&m.type=='مصرف'&&m.date.startsWith(todayKey)).fold(0.0,(sum,m)=>sum+m.qty);
   if(used<=0)return const SizedBox.shrink();
   return Card(child:ListTile(leading:const Icon(Icons.today,color:navy),title:Text(name),subtitle:const Text('مصرف ثبت‌شده امروز'),trailing:Text(cash(used)+' کیلو')));
  }),
  const Divider(),const Text('تاریخچه ورود و مصرف',style:TextStyle(fontWeight:FontWeight.bold,fontSize:18,color:navy)),
  if(stockMoves.isEmpty) const Text('هنوز ورودی یا مصرفی ثبت نشده است.'),
  ...stockSummary.keys.map((name){final used=stockMoves.where((m)=>m.name==name&&m.type=='مصرف').fold(0.0,(s,m)=>s+m.qty);return Card(child:ListTile(leading:const Icon(Icons.insights,color:navy),title:Text('مجموع مصرف $name'),trailing:Text(cash(used)+' کیلو',style:const TextStyle(color:Colors.deepOrange,fontWeight:FontWeight.bold))));}),
  ...stockMoves.map((m)=>Card(child:ListTile(leading:Icon(m.type=='ورود'?Icons.add_circle_outline:Icons.remove_circle_outline),title:Text(m.name+' — '+m.type),subtitle:Text(m.date+(m.note.isEmpty?'':' • '+m.note)),trailing:Text((m.type=='ورود'?'+':'−')+cash(m.qty)+' کیلو')))),
 ]);
 void addEntry(String type){final p=TextEditingController(),a=TextEditingController(),n=TextEditingController();showDialog(context:context,builder:(d)=>AlertDialog(title:Text('ثبت '+type),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:p,decoration:const InputDecoration(labelText:'نام شخص')),TextField(controller:a,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'مبلغ تومان')),TextField(controller:n,decoration:const InputDecoration(labelText:'توضیحات'))]),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('لغو')),FilledButton(onPressed:()async{if(numOf(a.text)<=0)return;entries.insert(0,Entry(p.text,type,n.text,today(),numOf(a.text)));await save();setState((){});if(d.mounted)Navigator.pop(d);},child:const Text('ثبت'))]));}

 void editPayment(Inv inv,Payment payment){
  final amount=TextEditingController(text:payment.amount.toStringAsFixed(0));
  showDialog(context:context,builder:(d)=>AlertDialog(
   title:const Text('اصلاح مبلغ پرداخت'),
   content:TextField(controller:amount,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'مبلغ صحیح پرداخت (تومان)')),
   actions:[
    TextButton(onPressed:()=>Navigator.pop(d),child:const Text('لغو')),
    FilledButton(onPressed:()async{
     final value=numOf(amount.text);
     final otherPaid=inv.paid-payment.amount;
     if(value<0||otherPaid+value>inv.total){setState(()=>message='مجموع پرداخت‌ها نمی‌تواند از مبلغ فاکتور بیشتر شود.');return;}
     payment.amount=value;
     await save();setState(()=>message='پرداخت اصلاح شد؛ مانده جدید: ${cash(inv.remaining)} تومان');
     if(d.mounted)Navigator.pop(d);
    },child:const Text('ذخیره تغییرات')),
   ],
  ));
 }

 void addPayment(Inv inv){
  final amount=TextEditingController(),note=TextEditingController();
  showDialog(context:context,builder:(d)=>AlertDialog(
   title:Text('ثبت دریافت از ${inv.customer}'),
   content:Column(mainAxisSize:MainAxisSize.min,children:[
    Text('مانده فعلی: ${cash(inv.remaining)} تومان'),
    TextField(controller:amount,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'مبلغ دریافتی (تومان)')),
    TextField(controller:note,decoration:const InputDecoration(labelText:'توضیحات / روش پرداخت')),
   ]),
   actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('لغو')),
    FilledButton(onPressed:()async{
     final value=numOf(amount.text);
     if(value<=0||value>inv.remaining){setState(()=>message=value>inv.remaining?'مبلغ از مانده بدهی بیشتر است.':'مبلغ معتبر وارد کن.');return;}
     inv.payments.add(Payment(today(),value,note.text.trim()));
     await save();setState((){message='پرداخت ثبت شد؛ مانده جدید: ${cash(inv.remaining)} تومان';});
     if(d.mounted)Navigator.pop(d);
    },child:const Text('ثبت پرداخت'))]
  ));
 }

 Future<Uint8List> invoicePdf(Inv inv) async {
  const double width=794,height=1123,margin=48;
  final recorder=ui.PictureRecorder();
  final canvas=Canvas(recorder,Rect.fromLTWH(0,0,width,height));
  canvas.drawRect(const Rect.fromLTWH(0,0,width,height),Paint()..color=Colors.white);
  canvas.scale(2);
  double y=margin;
  void drawText(String value,{double size=22,bool bold=false,Color color=Colors.black}) {
   final tp=TextPainter(text:TextSpan(text:value,style:TextStyle(fontSize:size,fontWeight:bold?FontWeight.bold:FontWeight.normal,color:color)),textDirection:ui.TextDirection.rtl,maxLines:2);
   tp.layout(maxWidth:width-2*margin);
   tp.paint(canvas,Offset(width-margin-tp.width,y));
   y+=tp.height+12;
  }
  void rule(){canvas.drawLine(Offset(margin,y),Offset(width-margin,y),Paint()..color=const Color(0xffcbd5e1)..strokeWidth=1);y+=18;}
  drawText('بستنی فروشی بابایی',size:30,bold:true,color:const Color(0xff071b43));
  drawText('فاکتور فروش',size:25,bold:true);
  drawText('شماره فاکتور: ${invoices.indexOf(inv)+1}    تاریخ: ${inv.date}');
  drawText('نام مشتری: ${inv.customer}',bold:true);
  rule(); drawText('شرح کالاها',size:22,bold:true);
  for(final line in inv.lines){drawText(line.name,size:20,bold:true);drawText('${cash(line.qty)} کیلوگرم × ${cash(line.price)} تومان = ${cash(line.total)} تومان',size:18);}
  rule();
  drawText('جمع کالاها: ${cash(inv.lines.fold(0.0,(a,l)=>a+l.total))} تومان');
  drawText('تخفیف: ${cash(inv.discount)} تومان');
  drawText('مبلغ نهایی: ${cash(inv.total)} تومان',size:25,bold:true,color:const Color(0xff071b43));
  drawText('مجموع پرداختی: ${cash(inv.paid)} تومان');
  drawText('مانده بدهی: ${cash(inv.remaining)} تومان',size:23,bold:true,color:inv.remaining>0?Colors.red:Colors.green);
  rule(); drawText('سوابق پرداخت',size:22,bold:true);
  if(inv.payments.isEmpty)drawText('پرداختی ثبت نشده است.');
  for(final payment in inv.payments){drawText('${payment.date} — ${cash(payment.amount)} تومان ${payment.note}',size:17);}
  drawText('با تشکر از خرید شما',size:20,bold:true,color:const Color(0xff071b43));
  final picture=recorder.endRecording();
  final image=await picture.toImage((width*2).round(),(height*2).round());
  final data=await image.toByteData(format:ui.ImageByteFormat.png);
  final doc=pw.Document();
  doc.addPage(pw.Page(pageFormat:pdf.PdfPageFormat.a4,build:(context)=>pw.Center(child:pw.Image(pw.MemoryImage(data!.buffer.asUint8List()),fit:pw.BoxFit.contain))));
  return doc.save();
 }
 Future<void> printInvoice(Inv inv) async {final bytes=await invoicePdf(inv);await Printing.layoutPdf(onLayout:(_)=>bytes);}

 void newInvoice(){
  final customer=TextEditingController(),name=TextEditingController(),
    cartons=TextEditingController(text:'1'),kgPerCarton=TextEditingController(text:'5'),
    pricePerKg=TextEditingController(),costPerKg=TextEditingController(),
    discountValue=TextEditingController(text:'20'),paid=TextEditingController(text:'0');
  final lines=<Line>[];
  Future<void> addInvoiceItemsByVoice(StateSetter refresh)async{
   if(!ready)ready=await speech.initialize();
   if(!ready){setState(()=>message='تشخیص صدای فارسی روی گوشی در دسترس نیست.');return;}
   setState(()=>message='نام و تعداد چند کالا را پشت سر هم بگو؛ مثال: ۱۰ کارتن موز و ۵ کارتن شکلاتی.');
   await speech.listen(localeId:'fa_IR',listenFor:const Duration(seconds:30),pauseFor:const Duration(seconds:4),onResult:(result)async{
    if(!result.finalResult)return;
    await speech.stop();
    final spoken=normalizeDigits(result.recognizedWords).replaceAll('ي','ی').replaceAll('ك','ک').replaceAll('،',' ').replaceAll('؛',' ').trim();
    const numberWords='یک|یه|دو|سه|چهار|پنج|شش|شیش|هفت|هشت|نه|ده|یازده|دوازده|سیزده|چهارده|پانزده|شانزده|هفده|هجده|نوزده|بیست|سی|چهل|پنجاه|شصت|هفتاد|هشتاد|نود|صد';
    final numberToken='(?:\\d+(?:\\.\\d+)?|$numberWords)';
    final found=<String>[];
    final matchedRanges=<List<int>>[];
    final entries=productCatalog.entries.toList()..sort((a,b)=>b.key.length.compareTo(a.key.length));
    for(final entry in entries){
     final product=entry.key;
     final optionalIceCream=product.startsWith('بستنی ')?'':'(?:بستنی)?\\\\s*';
     final match=RegExp('($numberToken)\\\\s*(کارتن|کارتون|کیلوگرم|کیلو)?\\\\s*'+optionalIceCream+RegExp.escape(product),caseSensitive:false).firstMatch(spoken);
     if(match!=null&&matchedRanges.any((range)=>match.start<range[1]&&match.end>range[0]))continue;
     if(match==null)continue;
     matchedRanges.add([match.start,match.end]);
     final rawQty=match.group(1)!;
     final quantity=double.tryParse(rawQty)??spokenNumber(rawQty);
     if(quantity==null||quantity<=0)continue;
     final unit=match.group(2)??'کارتن';
     final kgPerCarton=entry.value['kgPerCarton']??5;
     final cartons=unit.startsWith('کیلو')?quantity/kgPerCarton:quantity;
     final totalKg=unit.startsWith('کیلو')?quantity:quantity*kgPerCarton;
     final price=entry.value['pricePerKg']??0;
     final cost=entry.value['costPerKg']??0;
     if(price<=0){found.add('$product: قیمت فروش در دفترچه کالا ثبت نشده');continue;}
     if(lines.any((line)=>line.name.startsWith(product+' ('))){
      found.add('$product: قبلاً در فاکتور اضافه شده؛ برای جلوگیری از ثبت تکراری نادیده گرفته شد');
      continue;
     }
     lines.add(Line('$product (${cash(cartons)} کارتن)',totalKg,'کیلوگرم',price,cost));
     found.add('$product: ${cash(cartons)} کارتن، ${cash(totalKg)} کیلو');
    }
    if(found.isEmpty){
     setState(()=>message='کالاها یا تعدادها تشخیص داده نشدند. نام کالاها را ابتدا در دفترچه کالا ذخیره کن. متن شنیده‌شده: ${result.recognizedWords}');
    }else{
     refresh((){});
     setState(()=>message='نتیجه تشخیص گفتار:\\n'+found.join('\\n'));
    }
   });
   refresh((){});
  }
  String discountMode='درصدی';
  double subtotal()=>lines.fold(0.0,(s,l)=>s+l.total);
  double discountPercent()=>discountMode=='درصدی'?numOf(discountValue.text).clamp(0,100).toDouble():0;
  double discountAmount()=>discountMode=='درصدی'?subtotal()*discountPercent()/100:numOf(discountValue.text).clamp(0,subtotal()).toDouble();
  showDialog(context:context,builder:(d)=>StatefulBuilder(builder:(d,refresh)=>AlertDialog(
   title:const Text('فاکتور جدید'),
   content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
    TextField(controller:customer,decoration:const InputDecoration(labelText:'نام مشتری')),
    const Divider(),
    if(productCatalog.isNotEmpty)FilledButton.icon(onPressed:()=>addInvoiceItemsByVoice(refresh),icon:const Icon(Icons.mic),label:const Text('افزودن چند کالا با گفتار فارسی')),
    if(productCatalog.isNotEmpty)Align(alignment:Alignment.centerRight,child:TextButton.icon(onPressed:(){showDialog(context:context,builder:(pick)=>AlertDialog(title:const Text('انتخاب کالای ذخیره‌شده'),content:SizedBox(width:double.maxFinite,child:ListView(shrinkWrap:true,children:productCatalog.entries.map((entry)=>ListTile(title:Text(entry.key),subtitle:Text('هر کیلو: ${cash(entry.value['pricePerKg']??0)} تومان • هر کارتن: ${cash(entry.value['kgPerCarton']??5)} کیلو'),onTap:(){name.text=entry.key;kgPerCarton.text=(entry.value['kgPerCarton']??5).toString();pricePerKg.text=(entry.value['pricePerKg']??0).toString();costPerKg.text=(entry.value['costPerKg']??0).toString();Navigator.pop(pick);refresh((){});})).toList())),actions:[TextButton(onPressed:()=>Navigator.pop(pick),child:const Text('بستن'))]));},icon:const Icon(Icons.inventory_2_outlined),label:const Text('انتخاب کالای ذخیره‌شده'))),
    TextField(controller:name,decoration:const InputDecoration(labelText:'نوع بستنی / نام کالا')),
    Row(children:[
     Expanded(child:TextField(controller:cartons,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'تعداد کارتن'))),
     const SizedBox(width:8),
     Expanded(child:TextField(controller:kgPerCarton,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'کیلو در هر کارتن',hintText:'پیش‌فرض ۵'))),
    ]),
    TextField(controller:pricePerKg,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'قیمت فروش هر کیلو (تومان)')),
    TextField(controller:costPerKg,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'قیمت خرید هر کیلو (اختیاری؛ برای سود)')),
    FilledButton.tonal(onPressed:()async{
     final count=numOf(cartons.text),kg=numOf(kgPerCarton.text),price=numOf(pricePerKg.text),cost=numOf(costPerKg.text);
     if(name.text.trim().isEmpty||count<=0||kg<=0||price<=0){setState(()=>message='نام کالا، تعداد، وزن و قیمت فروش را درست وارد کن.');return;}
     final totalKg=count*kg;
     final productName=name.text.trim();
     productCatalog[productName]={'kgPerCarton':kg,'pricePerKg':price,'costPerKg':cost};
     lines.add(Line('$productName (${cash(count)} کارتن)',totalKg,'کیلوگرم',price,cost));
     await save();
     name.clear();cartons.text='1';kgPerCarton.text='5';pricePerKg.clear();costPerKg.clear();
     refresh((){});
    },child:const Text('افزودن کالا به فاکتور')),
    if(lines.isNotEmpty)...[
     const Divider(),
     const Align(alignment:Alignment.centerRight,child:Text('اقلام فاکتور',style:TextStyle(fontWeight:FontWeight.bold))),
     ...lines.asMap().entries.map((entry)=>ListTile(
      contentPadding:EdgeInsets.zero,
      title:Text(entry.value.name),
      subtitle:Text('${cash(entry.value.qty)} کیلو × ${cash(entry.value.price)} تومان'),
      trailing:Row(mainAxisSize:MainAxisSize.min,children:[
       Text('${cash(entry.value.total)} تومان'),
       IconButton(tooltip:'حذف کالا',onPressed:()=>refresh(()=>lines.removeAt(entry.key)),icon:const Icon(Icons.delete_outline,color:Colors.red))
      ]),
     )),
    ],
    const Divider(),
    Text('جمع کالاها: ${cash(subtotal())} تومان'),
    const Align(alignment:Alignment.centerRight,child:Text('نوع تخفیف')),
    Wrap(spacing:8,children:[
     ChoiceChip(label:const Text('درصدی'),selected:discountMode=='درصدی',onSelected:(_)=>refresh(()=>discountMode='درصدی')),
     ChoiceChip(label:const Text('مبلغ ثابت'),selected:discountMode=='مبلغی',onSelected:(_)=>refresh(()=>discountMode='مبلغی')),
    ]),
    TextField(controller:discountValue,keyboardType:TextInputType.number,
     decoration:InputDecoration(labelText:discountMode=='درصدی'?'درصد تخفیف (مثلاً ۲۰)':'مبلغ تخفیف (تومان)',suffixText:discountMode=='درصدی'?'٪':'تومان'),
     onChanged:(_)=>refresh((){})),
    Text('مبلغ کسرشده بابت تخفیف: ${cash(discountAmount())} تومان',style:const TextStyle(color:Colors.green,fontWeight:FontWeight.w600)),
    Text('مبلغ نهایی قابل پرداخت: ${cash((subtotal()-discountAmount()).clamp(0,double.infinity))} تومان',style:const TextStyle(fontWeight:FontWeight.bold,fontSize:17)),
    TextField(controller:paid,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'دریافتی اولیه (تومان)'),onChanged:(_)=>refresh((){})),
    Text('مانده پس از دریافتی: ${cash(((subtotal()-discountAmount())-numOf(paid.text)).clamp(0,double.infinity))} تومان'),
   ])),
   actions:[
    TextButton(onPressed:()=>Navigator.pop(d),child:const Text('لغو')),
    FilledButton(onPressed:()async{
     if(lines.isEmpty)return;
     if(discountMode=='درصدی'&&(numOf(discountValue.text)<0||numOf(discountValue.text)>100))return;
     final finalTotal=(subtotal()-discountAmount()).clamp(0,double.infinity).toDouble();
     final initialPaid=numOf(paid.text);
     if(initialPaid<0||initialPaid>finalTotal){setState(()=>message='دریافتی نباید منفی یا بیشتر از مبلغ فاکتور باشد.');return;}
     final inv=Inv(customer.text.trim().isEmpty?'مشتری نقدی':customer.text.trim(),today(),discountAmount(),discountPercent(),discountMode,List.of(lines),initialPaid>0?[Payment(today(),initialPaid,'پرداخت هنگام صدور فاکتور')]:[]);
     invoices.insert(0,inv);
     await save();setState(()=>message='فاکتور ثبت شد؛ مانده بدهی: ${cash(inv.remaining)} تومان');
     if(d.mounted)Navigator.pop(d);
    },child:const Text('ثبت فاکتور')),
   ],
  )));
 }
 Widget stat(String label,double amount)=>Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(label),Text(cash(amount)+' تومان',style:const TextStyle(fontWeight:FontWeight.bold,fontSize:17))])));
 Widget home()=>ListView(padding:const EdgeInsets.all(14),children:[const Text('Babaei',style:TextStyle(fontSize:28,fontWeight:FontWeight.w900,color:navy)),const Text('مدیریت هوشمند بستنی فروشی بابایی',style:TextStyle(color:Colors.black54)),const SizedBox(height:10),const Text('خلاصه حساب امروز',style:TextStyle(fontSize:22,fontWeight:FontWeight.bold,color:navy)),stat('فروش امروز',sales),stat('سود ناخالص امروز',profit),stat('طلب باقی‌مانده',receivable),stat('بدهی باقی‌مانده',payable),FilledButton.icon(onPressed:newInvoice,icon:const Icon(Icons.receipt),label:const Text('فاکتور جدید')),...invoices.take(5).map((i)=>ListTile(title:Text(i.customer),subtitle:Text(i.date),trailing:Text(cash(i.total)+' تومان')))]);
 Widget voicePage()=>ListView(padding:const EdgeInsets.all(14),children:[const Text('ثبت خرید با صدا',style:TextStyle(fontSize:22,fontWeight:FontWeight.bold)),Text(message),FilledButton.icon(onPressed:()async{if(listening){await speech.stop();setState(()=>listening=false);}else{await voiceStart();}},icon:const Icon(Icons.mic),label:Text(listening?'توقف':'شروع صحبت')),TextField(controller:voice,decoration:InputDecoration(labelText:'یا جمله را تایپ کن',suffixIcon:IconButton(onPressed:saveVoice,icon:const Icon(Icons.check)))),...purchases.map((p)=>Card(child:ListTile(title:Text(p))))]);
 Widget invoicePage()=>ListView(padding:const EdgeInsets.all(14),children:[
  FilledButton.icon(onPressed:newInvoice,icon:const Icon(Icons.add),label:const Text('ثبت فاکتور جدید')),
  const SizedBox(height:8),
  ...invoices.map((i)=>Card(child:ExpansionTile(
   title:Text(i.customer),
   subtitle:Text(i.date+' • مبلغ: '+cash(i.total)+' تومان • مانده: '+cash(i.remaining)+' تومان'),
   children:[
    ...i.lines.map((l)=>ListTile(title:Text(l.name),subtitle:Text(cash(l.qty)+' کیلو × '+cash(l.price)),trailing:Text(cash(l.total)+' تومان'))),
    ListTile(title:const Text('جمع تخفیف'),subtitle:Text(i.discountMode=='درصدی'?'تخفیف ${cash(i.discountPercent)} درصد':'تخفیف مبلغ ثابت'),trailing:Text(cash(i.discount)+' تومان')),
    ListTile(title:const Text('مبلغ نهایی فاکتور'),trailing:Text(cash(i.total)+' تومان')),
    ListTile(title:const Text('مجموع دریافتی'),trailing:Text(cash(i.paid)+' تومان')),
    ListTile(title:const Text('مانده بدهی'),trailing:Text(cash(i.remaining)+' تومان',style:TextStyle(color:i.remaining>0?Colors.red:Colors.green,fontWeight:FontWeight.bold))),
    if(i.payments.isNotEmpty)const ListTile(title:Text('تاریخچه پرداخت‌ها')),
    ...i.payments.asMap().entries.map((entry){final index=entry.key,payment=entry.value;final paidBefore=i.payments.take(index+1).fold(i.legacyPaid,(sum,p)=>sum+p.amount);final balance=(i.total-paidBefore).clamp(0,double.infinity).toDouble();return ListTile(dense:true,leading:const Icon(Icons.payments_outlined),title:Text(cash(payment.amount)+' تومان'),subtitle:Text(payment.date+(payment.note.isEmpty?'':' • '+payment.note)+'\nمانده پس از پرداخت: ${cash(balance)} تومان'),isThreeLine:true,trailing:IconButton(tooltip:'اصلاح مبلغ پرداخت',icon:const Icon(Icons.edit_outlined),onPressed:()=>editPayment(i,payment)));}),
    if(i.remaining>0)Padding(padding:const EdgeInsets.all(12),child:FilledButton.icon(onPressed:()=>addPayment(i),icon:const Icon(Icons.add_card),label:const Text('ثبت پرداخت جدید'))),
    Padding(padding:const EdgeInsets.fromLTRB(12,0,12,12),child:OutlinedButton.icon(onPressed:()=>printInvoice(i),icon:const Icon(Icons.print),label:const Text('چاپ / خروجی PDF فاکتور'))),
   ],
  )))
 ]);

 String monthLabel(String key)=>key;
 double monthSales(String key)=>invoices.where((i)=>i.date.startsWith(key)).fold(0.0,(a,i)=>a+i.total);
 double monthDiscount(String key)=>invoices.where((i)=>i.date.startsWith(key)).fold(0.0,(a,i)=>a+i.discount);
 double monthPayments(String key)=>invoices.expand((i)=>i.payments).where((p)=>p.date.startsWith(key)).fold(0.0,(a,p)=>a+p.amount);
 Widget reportPage(){
  final months=<String>{DateFormat('yyyy-MM').format(DateTime.now()),...invoices.map((i)=>i.date.length>=7?i.date.substring(0,7):''),...invoices.expand((i)=>i.payments).map((p)=>p.date.length>=7?p.date.substring(0,7):'')}..remove('');
  final sorted=months.toList()..sort((a,b)=>b.compareTo(a));
  if(!months.contains(selectedReportMonth))selectedReportMonth=sorted.isEmpty?DateFormat('yyyy-MM').format(DateTime.now()):sorted.first;
  final selectedInvoices=invoices.where((i)=>i.date.startsWith(selectedReportMonth)).toList();
  final issued=monthSales(selectedReportMonth),discount=monthDiscount(selectedReportMonth),received=monthPayments(selectedReportMonth);
  final open=selectedInvoices.fold(0.0,(a,i)=>a+i.remaining);
  final customers=<String,double>{};
  for(final i in selectedInvoices){customers[i.customer]=(customers[i.customer]??0)+i.total;}
  return ListView(padding:const EdgeInsets.all(14),children:[
   const Text('گزارش فروش و دریافت‌ها',style:TextStyle(fontSize:22,fontWeight:FontWeight.bold,color:navy)),
   DropdownButtonFormField<String>(value:selectedReportMonth,decoration:const InputDecoration(labelText:'ماه گزارش'),items:sorted.map((m)=>DropdownMenuItem(value:m,child:Text(m))).toList(),onChanged:(v){if(v!=null)setState(()=>selectedReportMonth=v);}),
   const SizedBox(height:8),stat('فروش نهایی فاکتورهای این ماه',issued),stat('تخفیف‌های این ماه',discount),
   stat('دریافتی‌های ثبت‌شده در این ماه',received),stat('مانده فاکتورهای صادرشده در این ماه',open),
   const Text('فروش به تفکیک مشتری',style:TextStyle(fontWeight:FontWeight.bold,fontSize:18,color:navy)),
   if(customers.isEmpty)const Text('در این ماه فاکتوری ثبت نشده است.'),
   ...customers.entries.map((e)=>Card(child:ListTile(title:Text(e.key),trailing:Text(cash(e.value)+' تومان')))),
   const Text('جزئیات فاکتورهای ماه',style:TextStyle(fontWeight:FontWeight.bold,fontSize:18,color:navy)),
   ...selectedInvoices.map((i)=>ListTile(title:Text(i.customer),subtitle:Text(i.date+' • تخفیف '+cash(i.discount)),trailing:Text(cash(i.total)+' تومان'))),
  ]);
 }

 Widget accountPage()=>ListView(padding:const EdgeInsets.all(14),children:[
  const Text('حساب مشتریان و مانده بدهی',style:TextStyle(fontSize:21,fontWeight:FontWeight.bold,color:navy)),
  Card(child:ListTile(title:const Text('کل طلب فاکتورهای باز'),trailing:Text(cash(receivable)+' تومان',style:const TextStyle(fontWeight:FontWeight.bold,color:Colors.red)))),
  ...((){
   final grouped=<String,List<Inv>>{};
   for(final inv in invoices){grouped.putIfAbsent(inv.customer,()=>[]).add(inv);}
   return grouped.entries.map((entry){
    final list=entry.value;
    final due=list.fold(0.0,(a,i)=>a+i.remaining);
    final total=list.fold(0.0,(a,i)=>a+i.total);
    final paid=list.fold(0.0,(a,i)=>a+i.paid);
    final paymentHistory=list.expand((invoice)=>invoice.payments.map((payment)=>MapEntry(invoice,payment))).toList()..sort((a,b)=>a.value.date.compareTo(b.value.date));
    return Card(child:ExpansionTile(
     title:Text(entry.key),
     subtitle:Text('کل فاکتورها: ${cash(total)} تومان • مانده: ${cash(due)} تومان'),
     children:[
      ListTile(title:const Text('مجموع پرداختی'),trailing:Text(cash(paid)+' تومان')),
      const ListTile(title:Text('گردش پرداخت‌های مشتری')),
      ...paymentHistory.map((item)=>ListTile(dense:true,leading:const Icon(Icons.payments_outlined,color:Colors.green),title:Text('${cash(item.value.amount)} تومان'),subtitle:Text('${item.value.date} • فاکتور ${item.key.date}'+(item.value.note.isEmpty?'':' • '+item.value.note)))),
      ...list.map((i)=>ListTile(
       title:Text('فاکتور ${i.date}'),
       subtitle:Text('مبلغ: ${cash(i.total)} • پرداخت: ${cash(i.paid)} • مانده: ${cash(i.remaining)}'),
       trailing:i.remaining>0?IconButton(icon:const Icon(Icons.add_card),tooltip:'ثبت دریافت',onPressed:()=>addPayment(i)):const Icon(Icons.check_circle,color:Colors.green),
      )),
     ],
    ));
   }).toList();
  })(),
  const Divider(),
  const Text('حساب‌های دستی و سایر بدهی‌ها',style:TextStyle(fontWeight:FontWeight.bold)),
  Wrap(spacing:8,runSpacing:8,children:[FilledButton.tonal(onPressed:()=>addEntry('طلب'),child:const Text('ثبت طلب')),FilledButton.tonal(onPressed:()=>addEntry('بدهی'),child:const Text('ثبت بدهی')),OutlinedButton(onPressed:()=>addEntry('وصول طلب'),child:const Text('وصول طلب')),OutlinedButton(onPressed:()=>addEntry('پرداخت بدهی'),child:const Text('پرداخت بدهی'))]),
  Text('طلب کل: '+cash(receivable)+' تومان'),Text('بدهی باقی‌مانده: '+cash(payable)+' تومان'),
  ...entries.map((e)=>Card(child:ListTile(title:Text(e.person+' — '+e.type),subtitle:Text(e.note+' • '+e.date),trailing:Text(cash(e.amount)+' تومان'))))
 ]);
 @override Widget build(BuildContext c){final pages=[home(),voicePage(),invoicePage(),accountPage(),inventoryPage(),reportPage(),expensePage(),aiPage(),const Calculator()];return Directionality(textDirection:ui.TextDirection.rtl,child:Scaffold(appBar:AppBar(title:const Text('Babaei | بستنی فروشی بابایی'),centerTitle:true),body:SafeArea(child:pages[tab]),bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:(i)=>setState(()=>tab=i),destinations:const [NavigationDestination(icon:Icon(Icons.home),label:'خانه'),NavigationDestination(icon:Icon(Icons.mic),label:'خرید صوتی'),NavigationDestination(icon:Icon(Icons.receipt_long),label:'فاکتور'),NavigationDestination(icon:Icon(Icons.account_balance_wallet),label:'حساب‌ها'),NavigationDestination(icon:Icon(Icons.inventory_2),label:'موجودی'),NavigationDestination(icon:Icon(Icons.bar_chart),label:'گزارش'),NavigationDestination(icon:Icon(Icons.payments),label:'هزینه‌ها'),NavigationDestination(icon:Icon(Icons.smart_toy),label:'دستیار AI'),NavigationDestination(icon:Icon(Icons.calculate),label:'ماشین‌حساب')])));}
}
class Calculator extends StatefulWidget{const Calculator({super.key});@override State<Calculator> createState()=>_CalculatorState();}
class _CalculatorState extends State<Calculator>{final a=TextEditingController(),b=TextEditingController();String op='+',result='0';void calculate(){final x=numOf(a.text),y=numOf(b.text);double? z;if(op=='+')z=x+y;if(op=='−')z=x-y;if(op=='×')z=x*y;if(op=='÷'&&y!=0)z=x/y;setState(()=>result=z==null?'تقسیم بر صفر ممکن نیست':cash(z));}@override Widget build(BuildContext c)=>ListView(padding:const EdgeInsets.all(18),children:[const Text('ماشین‌حساب',style:TextStyle(fontSize:22,fontWeight:FontWeight.bold)),TextField(controller:a,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'عدد اول')),Wrap(spacing:8,children:['+','−','×','÷'].map((s)=>ChoiceChip(label:Text(s),selected:op==s,onSelected:(_)=>setState(()=>op=s))).toList()),TextField(controller:b,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'عدد دوم')),FilledButton(onPressed:calculate,child:const Text('محاسبه')),const SizedBox(height:18),Text('نتیجه: '+result,style:const TextStyle(fontSize:22,fontWeight:FontWeight.bold))]);}
