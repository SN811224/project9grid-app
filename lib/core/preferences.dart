import '../mobile/device.dart';
import 'work_settings.dart';
import 'contact_index.dart';
export 'contact_index.dart';
import 'black_diamond.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const ink = Color(0xFF153D60);
const teal = Color(0xFF00786D);
const ocean = LinearGradient(colors: [ink,Color(0xFF135C70)],end:Alignment.bottomRight);
const tierNames = ['銀級','金級','白金級','黑鑽級'];

class Preferences {
  static const profileLabels = ['姓名', '員工編號', '登入字號'];
  static const profileKey = 'grid_header_profile_v1';
  static List<String> get profile {
    final raw = Supabase.instance.client.auth.currentUser?.userMetadata?[profileKey];
    return List.generate(profileLabels.length, (i) =>
      raw is List && i < raw.length && raw[i] is String ? raw[i].toString().trim() : '');
  }

  static const defaults = [30,40,15,25,15,25,50000,100000,200000,1000000,2000000,3000000];
  static final revision = ValueNotifier<int>(0);
  static Object? _source;
  static List<int> _cached=defaults;
  static List<int> get values {
    final raw = Supabase.instance.client.auth.currentUser?.userMetadata?['grid_preferences_v1'];
    if(raw==null)return defaults;
    if(identical(raw,_source))return _cached;
    if (raw is List && raw.length == defaults.length && raw.every((v)=>v is int)) {
      _source=raw;return _cached=List<int>.from(raw);
    }
    return defaults;
  }
  static String label(int group,int light) {
    final a = values[group*2], b = values[group*2+1];
    return ['${b+1} 天以上未聯絡','${a+1}–$b 天未聯絡','$a 天內有聯絡'][light];
  }
  static String tier(double annual,double single) {
    final v = values;
    for (int i=3;i>0;i--) {
      if (annual >= v[5+i] || single >= v[8+i]) return tierNames[i];
    }
    return tierNames.first;
  }
}

class OceanPanel extends StatelessWidget {
  final Widget child;
  const OceanPanel({super.key,required this.child});
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(gradient:ocean,borderRadius:BorderRadius.circular(22)),
    child: DefaultTextStyle.merge(style:const TextStyle(color:Colors.white),child:child));
}

class ContactSearch extends StatelessWidget {
  const ContactSearch({super.key,required this.controller,required this.onChange,required this.index});
  final TextEditingController controller;
  final VoidCallback onChange;
  final ContactIndex index;
  @override
  Widget build(BuildContext context){
    final counts=index.counts;
    Widget filter(int? i,String label,Color color,int count){
      final active=index.selected==i;
      void toggle(){index.selected=active?null:i; onChange();}
      return Expanded(child:Semantics(onTap:toggle,selected:active,button:true,label:'$label $count 人',excludeSemantics:true,
        child:Material(color:active?Colors.white:Colors.transparent,borderRadius:BorderRadius.circular(10),
          child:InkWell(borderRadius:BorderRadius.circular(10),onTap:toggle,child:Padding(padding:const EdgeInsets.symmetric(vertical:11,horizontal:3),
            child:FittedBox(fit:BoxFit.scaleDown,child:Row(mainAxisSize:MainAxisSize.min,children:[
              if(i!=null)...[Icon(Icons.circle,size:10,color:active?const [Color(0xFFBA2734),Color(0xFFB67700),teal][i]:color),const SizedBox(width:4)],
              Text('$label $count',style:TextStyle(fontSize:14,fontWeight:FontWeight.w700,color:active?ink:Colors.white)),
            ])))))));
    }
    return Padding(padding:const EdgeInsets.fromLTRB(16,4,16,8),child:OceanPanel(child:Column(children:[
      TextField(controller:controller,onChanged:(_)=>onChange(),style:const TextStyle(color:ink),
        decoration:InputDecoration(hintText:'搜尋姓名、電話、職業或公司',isDense:true,
          prefixIcon:const Icon(Icons.search),suffixIcon:controller.text.isEmpty?null:IconButton(
            tooltip:'清除搜尋',onPressed:(){controller.clear();onChange();},icon:const Icon(Icons.clear)))),
      const SizedBox(height:10),
      Row(children:[
        filter(null,'全部',Colors.white,counts[0]+counts[1]+counts[2]),
        filter(0,'紅燈',const Color(0xFFFF9295),counts[0]),
        filter(1,'黃燈',const Color(0xFFFFD36C),counts[1]),
        filter(2,'綠燈',const Color(0xFF6EE5BE),counts[2]),
      ]),
    ])));
  }
}

class PhoneNotice extends StatelessWidget {
  const PhoneNotice(this.phone,this.index,this.id,{super.key});
  final TextEditingController phone;
  final ContactIndex index;
  final Object? id;
  @override
  Widget build(BuildContext context)=>ValueListenableBuilder<TextEditingValue>(
    valueListenable:phone,builder:(context,v,child){
      final matches=index.sameNumber(v.text,id);
      if(matches.isEmpty)return const SizedBox.shrink();
      final names=matches.take(3).map((r)=>r['name']??'未命名').join('、');
      return Container(width:double.infinity,padding:const EdgeInsets.all(12),margin:const EdgeInsets.only(bottom:12),
        decoration:BoxDecoration(color:const Color(0xFFFFF3D9),borderRadius:BorderRadius.circular(12)),
        child:Text('這支電話也登記在 $names${matches.length>3?" 等 ${matches.length} 人":""} 名下。若為共用電話，可繼續儲存。',
          style:const TextStyle(color:Color(0xFF754600),height:1.5)));
    });
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState()=>_SettingsPageState();
}
class _SettingsPageState extends State<SettingsPage> {
  late final profileFields = Preferences.profile
      .map((value) => TextEditingController(text: value)).toList();
  late final controls = Preferences.values.map((x)=>TextEditingController(text:'$x')).toList();
  bool busy=false;
  String? error;
  @override
  void dispose(){for(final c in [...controls, ...profileFields]){c.dispose();}super.dispose();}
  int read(int i)=>int.tryParse(controls[i].text.replaceAll(',','').trim())??-1;
  Future<void> save() async {
    if(busy)return;
    final v = List.generate(12,read);
    for(final i in [0,2,4,6,9]){
      if(v[i] < (i<6?0:1) || v[i]>=v[i+1] || (i>=6 && v[i+1]>=v[i+2]) || v.any((e)=>e>999999999999)){
        setState(()=>error=i<6?'天數請填非負整數，黃燈上限須大於綠燈。':'請依金級、白金級、黑鑽級填入遞增的正整數金額。');
        return;
      }
    }
    setState((){busy=true;error=null;});
    try {
      await Supabase.instance.client.auth.updateUser(UserAttributes(data:{
        'grid_preferences_v1': v,
        Preferences.profileKey: profileFields.map((c) => c.text.trim()).toList(),
      }));
      Preferences.revision.value++;
      if(mounted) Navigator.pop(context,true);
    }catch(_){
      if(mounted)setState((){busy=false;error='設定未儲存，請檢查連線後重試。';});
    }
  }
  Widget entry(int i,String label)=>TextField(controller:controls[i],keyboardType:TextInputType.number,
    onChanged:(_)=>setState(()=>error=null),decoration:InputDecoration(labelText:label,isDense:true));
  Widget group(String title,Widget child)=>Card(margin:const EdgeInsets.only(bottom:12),
    child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      if(GiftPalette.byName.containsKey(title))GiftBadge(title) else Text(title,style:const TextStyle(fontSize:17,fontWeight:FontWeight.w800,color:ink)),const SizedBox(height:16),child])));
  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('設定'),actions:[TextButton(onPressed:busy?null:()=>setState((){
      for(int i=0;i<12;i++){controls[i].text='${Preferences.defaults[i]}';}
      error=null;
    }),child:const Text('還原預設'))]),
    bottomNavigationBar:SafeArea(child:Padding(padding:const EdgeInsets.all(12),child:Column(mainAxisSize:MainAxisSize.min,children:[
      if(error!=null)Text(error!,style:const TextStyle(color:Colors.red)),
      SizedBox(width:double.infinity,child:FilledButton(onPressed:busy?null:save,child:Text(busy?'儲存中…':'儲存設定')))]))),
    body:AbsorbPointer(absorbing:busy,child:ListView(padding:const EdgeInsets.all(16),children:[
      const DevicePanel(),
      group('首頁個人資料', Column(children: [
        for (var i = 0; i < profileFields.length; i++) ...[
          if (i > 0) const SizedBox(height: 14),
          TextField(
            controller: profileFields[i],
            autocorrect: false,
            enableSuggestions: i == 0,
            textInputAction: i == profileFields.length - 1
                ? TextInputAction.done : TextInputAction.next,
            decoration: InputDecoration(
              labelText: Preferences.profileLabels[i],
              isDense: true,
              prefixIcon: Icon(const [Icons.person_outline, Icons.badge_outlined,
                Icons.assignment_ind_outlined][i], color: teal),
            ),
          ),
        ],
      ])),
      Card(child:ListTile(leading:const Icon(Icons.event_available,color:teal),title:const Text('提醒與 iPhone 同步',style:TextStyle(fontWeight:FontWeight.w800)),subtitle:const Text('提前天數、行事曆訂閱、提醒事項捷徑'),trailing:const Icon(Icons.chevron_right),
        onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const WorkSettings())))),
      const SizedBox(height:12),
      const OceanPanel(child:Text('追蹤燈號  /  天數\n三份名單分開設定，從最近一次聯絡日算起。',style:TextStyle(height:1.65))),
      const SizedBox(height:12),
      for(int i=0;i<6;i+=2)group(['成交客戶','經營客戶','增員'][i~/2],Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[Expanded(child:entry(i,'綠燈上限')),const SizedBox(width:10),Expanded(child:entry(i+1,'黃燈上限'))]),
        const SizedBox(height:10),
        if(read(i)>=0 && read(i+1)>read(i))Wrap(spacing:12,children:[
          Text('綠 0–${read(i)} 天',style:const TextStyle(color:teal)),
          Text('黃 ${read(i)+1}–${read(i+1)} 天',style:const TextStyle(color:Color(0xFF996000))),
          Text('紅 ${read(i+1)+1} 天起',style:const TextStyle(color:Color(0xFFB83B40)))])])),
      const OceanPanel(child:Text('家庭送禮級距  /  新台幣元\n年繳、躉繳達門檻即升級（含當額）。兩者取較高級別，未達金級歸銀級。',style:TextStyle(height:1.65))),
      const SizedBox(height:12),
      for(int i=0;i<3;i++)group(tierNames[i+1],Row(children:[
        Expanded(child:entry(6+i,'年繳達')),const SizedBox(width:10),Expanded(child:entry(9+i,'躉繳達'))])),
    ])));
}
