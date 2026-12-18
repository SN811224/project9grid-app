import '../../core/work.dart';
import '../../core/preferences.dart';
import '../../core/money.dart';
import 'package:flutter/material.dart';

import '../../core/data/repo.dart';
import '../../core/navigation/shell_navigation.dart';
import '../../core/utils/text_utils.dart';
import '../../core/widgets/common_widgets.dart';
import '../policies/policies_page.dart';
import '../referrals/referral_tree_page.dart';
import '../../core/utils/follow_up_utils.dart';
import '../../core/utils/customer_utils.dart';
import 'package:intl/intl.dart';

class CustomersPage extends StatefulWidget {
  const CustomersPage({super.key});

  @override
  State<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends State<CustomersPage>
    with AutomaticKeepAliveClientMixin {
  final repo = Repo();
  final search = TextEditingController();
  final contactsIndex=ContactIndex(0);
  List<Map<String, dynamic>> rows = [];
  Map<String, DateTime> latestDates = {};
  int revision = 0;
  bool loading = true;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    shellIndexNotifier.addListener(_onTab);
    load();
  }

  DateTime? loadedAt;
  int seen=-1;
  void _onTab() {
    if (seen==Repo.changes && loadedAt!=null && DateTime.now().difference(loadedAt!).inSeconds<30) return;
    if (mounted && shellIndexNotifier.value == 1) load();
  }

  @override
  void dispose() {
    shellIndexNotifier.removeListener(_onTab);
    search.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final request = ++revision;
    final version=Repo.changes;
    try {
      final data = await Future.wait([repo.list('customers'),repo.dates('follow_logs','customer_id,contacted_at,created_at')]);
      if (!mounted || revision != request) return;
      final dates = <String, DateTime>{};
      for (final entry in data[1]) {
        final key = textOf(entry['customer_id']);
        final date = parseAnyDate(entry['contacted_at'] ?? entry['created_at']);
        if (date != null && (dates[key] == null || date.isAfter(dates[key]!))) dates[key] = date;
      }
      setState(() {
        seen=version; loadedAt=DateTime.now();
        rows = data[0];
        latestDates = dates;
        loading = false;
      });
    } catch (_) {
      if (!mounted || revision != request) return;
      setState(() => loading = false);
      snack(context,'客戶名單更新失敗，請重新整理');
    }
  }


  Future<void> edit([Map<String, dynamic>? row]) async {
    final name = TextEditingController(text: textOf(row?['name']));
    final phone = TextEditingController(text: textOf(row?['phone']));
    final birthday = TextEditingController(text: textOf(row?['birthday']));
    String sex=textOf(row?['rating_sex']);
    int jobClass = (row?['occupation_class'] as int?) ?? 0;
    final premium = TextEditingController(text: textOf(row?['annual_premium']));
    final notes = TextEditingController(text: textOf(row?['notes']));
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(context).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              children: [
                if (row == null)
                  addModalHeader(
                    context,
                    '新增成交客戶',
                    () => [
                      name.text,
                      phone.text,
                      birthday.text,
                      sex,
                      if(jobClass!=0) jobClass.toString(),
                      premium.text,
                      notes.text,
                    ].any((e) => e.trim().isNotEmpty),
                  )
                else
                  const Text(
                    '編輯成交客戶',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                const SizedBox(height: 18),
                field(name, '姓名 *'),
                field(phone, '手機'),
                PhoneNotice(phone,contactsIndex,row?['id']),
                field(birthday, '生日（民國YYY-MM-DD）'),
                DropdownButtonFormField<String>(initialValue:sex,
                  decoration:const InputDecoration(labelText:'保險計費性別',border:OutlineInputBorder()),
                  items:[for(final v in ['','男','女'])DropdownMenuItem(value:v,child:Text(v.isEmpty?'未設定':v))],
                  onChanged:(v)=>setSheetState(()=>sex=v??'')),
                const SizedBox(height:12),
                occupationClassField(jobClass,(value)=>setSheetState(()=>jobClass=value)),
                field(
                  premium,
                  '手動年繳備註（不列入保單加總）',
                  keyboardType: TextInputType.number,
                ),
                field(notes, '備註', maxLines: 3),
                FilledButton(
                  onPressed: () async {
                    if (name.text.trim().isEmpty) {
                      await showFormWarning(context, '姓名為必填欄位。');
                      return;
                    }
                    if (!isValidPhoneInput(phone.text)) {
                      await showFormWarning(context, '手機格式不正確，請重新輸入。');
                      return;
                    }
                    final birthdayCheck = normalizeBirthdayInput(birthday.text);
                    if (birthdayCheck == '__INVALID__') {
                      await showFormWarning(
                        context,
                        '生日格式不正確。請輸入民國年，例如 81-12-24；也可輸入西元 1981-12-24。',
                      );
                      return;
                    }
                    Navigator.pop(context, true);
                  },
                  child: const Text('儲存'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (saved != true) return;
    if (name.text.trim().isEmpty) {
      await showFormWarning(context, '姓名為必填欄位。');
      return;
    }
    if (!isValidPhoneInput(phone.text)) {
      await showFormWarning(context, '手機格式不正確，請重新輸入。');
      return;
    }
    final normalizedBirthday = normalizeBirthdayInput(birthday.text);
    if (normalizedBirthday == '__INVALID__') {
      await showFormWarning(
        context,
        '生日格式不正確。請輸入民國年，例如 81-12-24 或 081-12-24；也可輸入西元 1981-12-24。',
      );
      return;
    }

    final values = {
      'name': name.text.trim(),
      'phone': blank(phone.text),
      'birthday': normalizedBirthday,
      'rating_sex':blank(sex),
      'occupation_class': jobClass==0 ? null : jobClass,
      'annual_premium': double.tryParse(premium.text) ?? 0,
      'notes': blank(notes.text),
      'closed_date': row?['closed_date'] ??
          DateTime.now().toIso8601String().split('T').first,
    };

    if (row == null) {
      await repo.insert('customers', values);
    } else {
      await repo.update('customers', row['id'].toString(), values);
    }
    await load();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final filtered=contactsIndex.search(rows,latestDates,Preferences.values,search.text);
    return Scaffold(
      appBar: AppBar(title: const Text('成交客戶')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => edit(),
        icon: const Icon(Icons.add),
        label: const Text('新增'),
      ),
      body: Column(
        children: [
          ContactSearch(controller:search,index:contactsIndex,onChange:()=>setState((){})),
        Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? Center(child: Text(search.text.isNotEmpty||contactsIndex.selected!=null?'沒有符合條件的名單':'尚無成交客戶'))
                    : RefreshIndicator(
                        onRefresh: load,
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 18, 16, 100),
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final row = filtered[index];
                            return Card(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(22),
                              ),
                              child: ListTile(
                                onTap: () async {
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          CustomerDetailPage(customer: row),
                                    ),
                                  );
                                  if(mounted && (seen!=Repo.changes || loadedAt==null || DateTime.now().difference(loadedAt!).inSeconds>=30))await load();
                                },
                                title: Row(
                                  children: [
                                    followUpDot(
                                      FollowUpLight.values[contactsIndex.light(row)],
                                      size: 10,
                                    ),
                                    const SizedBox(width: 7),
                                    Expanded(
                                      child: Text(
                                        nameWithRocBirthday(
                                          row['name'],
                                          row['birthday'],
                                        ),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                subtitle: Text([textOf(row['phone']),contactsIndex.note(row)].where((v)=>v.isNotEmpty).join('  ·  ')),
                                trailing: PopupMenuButton<String>(
                                  onSelected: (value) async {
                                    if (value == 'edit') {
                                      await edit(row);
                                    } else {
                                      await confirmDelete(
                                        context,
                                        () async {
                                          await repo.remove(
                                            'customers',
                                            row['id'].toString(),
                                          );
                                          await load();
                                        },
                                      );
                                    }
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                      value: 'edit',
                                      child: Text('編輯'),
                                    ),
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Text('刪除'),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

class CustomerDetailPage extends StatefulWidget {
  const CustomerDetailPage({super.key, required this.customer});

  final Map<String, dynamic> customer;

  @override
  State<CustomerDetailPage> createState() => _CustomerDetailPageState();
}

class _CustomerDetailPageState extends State<CustomerDetailPage> {
  final repo = Repo();
  List<Map<String, dynamic>> contacts = [];
  List<Map<String, dynamic>> policies = [];
  List<Map<String, dynamic>> policyRiders = [];
  List<Map<String, dynamic>> logs = [];
  List<Map<String, dynamic>> engagementHistory = [];

  String get customerId => widget.customer['id'].toString();

  @override
  void initState() {
    super.initState();
    load();
  }

  late final Map<String,dynamic> detailCustomer = Map.of(widget.customer);

  static const labels=<String,String>{
    'name':'姓名','phone':'手機','birthday':'生日','rating_sex':'計費性別',
    'occupation_class':'職業等級','occupation':'原職業紀錄','notes':'備註',
  };

  Future<void> editProfile([String? only]) async {
    final draft=Map<String,dynamic>.of(detailCustomer);
    final keys=only==null?labels.keys.toList():<String>[only];
    final form=GlobalKey<FormState>();
    String? problem;
    bool saving=false;
    await showDialog<void>(
      context:context,barrierDismissible:false,
      builder:(ctx)=>StatefulBuilder(builder:(ctx,refresh){
        Future<void> save() async {
          if(saving || !form.currentState!.validate())return;
          final changes=<String,dynamic>{
            for(final k in keys)if(draft[k]!=detailCustomer[k])k:draft[k],
          };
          if(changes.isEmpty){Navigator.pop(ctx);return;}
          refresh((){saving=true;problem=null;});
          try{
            final updated=await repo.client.from('customers').update(changes)
              .eq('user_id',repo.uid).eq('id',customerId).select(changes.keys.join(',')).single();
            Repo.changes++;
            if(mounted)setState(()=>detailCustomer.addAll(updated));
            if(ctx.mounted)Navigator.pop(ctx);
          }catch(_){
            if(ctx.mounted)refresh((){saving=false;problem='儲存失敗，請檢查連線後再試';});
          }
        }
        Widget input(String k){
          if(k=='occupation_class')return occupationClassField(
            (draft[k] as int?)??0,(v)=>refresh(()=>draft[k]=v==0?null:v));
          if(k=='rating_sex')return DropdownButtonFormField<String>(
            initialValue:textOf(draft[k]),
            decoration:const InputDecoration(labelText:'計費性別',border:OutlineInputBorder()),
            items:[for(final v in ['','男','女'])DropdownMenuItem(value:v,child:Text(v.isEmpty?'未設定':v))],
            onChanged:(v)=>draft[k]=v==''?null:v,
          );
          return TextFormField(
            initialValue:textOf(detailCustomer[k]),autofocus:only!=null,
            keyboardType:k=='phone'?TextInputType.phone:k=='notes'?TextInputType.multiline:TextInputType.text,
            maxLines:k=='notes'?4:1,
            decoration:InputDecoration(labelText:labels[k],border:const OutlineInputBorder(),
              helperText:k=='birthday'?'民國或西元，例如 81-12-24':null),
            validator:(v){
              final value=(v??'').trim();
              if(k=='name' && value.isEmpty)return '請輸入姓名';
              if(k=='phone' && !isValidPhoneInput(value))return '手機格式不正確';
              if(k=='birthday' && normalizeBirthdayInput(value)=='__INVALID__')return '請確認生日格式';
              return null;
            },
            onChanged:(v)=>draft[k]=k=='birthday'?normalizeBirthdayInput(v.trim()):blank(v.trim()),
          );
        }
        return PopScope(canPop:!saving,child:AlertDialog(
          scrollable:true,
          title:Row(children:[
            Expanded(child:Text(only==null?'編輯客戶資料':'修改${labels[only]}')),
            IconButton(tooltip:'關閉',onPressed:saving?null:()=>Navigator.pop(ctx),icon:const Icon(Icons.close)),
          ]),
          content:SizedBox(width:420,child:AbsorbPointer(absorbing:saving,child:Form(key:form,
            child:Column(mainAxisSize:MainAxisSize.min,children:[
              for(final k in keys)Padding(padding:const EdgeInsets.only(top:12,bottom:4),child:input(k)),
              if(problem!=null)Text(problem!,style:const TextStyle(color:Colors.red)),
            ])))),
          actions:[
            TextButton(onPressed:saving?null:()=>Navigator.pop(ctx),child:const Text('取消')),
            FilledButton(onPressed:saving?null:save,child:Text(saving?'儲存中…':'儲存')),
          ],
        ));
      }),
    );
  }

  Widget profileRow(String k){
    final value=detailCustomer[k];
    final display=k=='birthday'?formatRocBirthday(value):k=='occupation_class'?
        (value==null?'未設定':'第 $value 類'):textOf(value);
    return InkWell(onTap:()=>editProfile(k),borderRadius:BorderRadius.circular(12),
      child:ConstrainedBox(constraints:const BoxConstraints(minHeight:48),child:Row(children:[
        Expanded(child:infoRow(labels[k]!,display)),
        const Icon(Icons.edit_outlined,size:18,color:Color(0xff00786d)),
      ])));
  }

  int detailRevision=0;
  bool detailReady=false;
  String? detailError;
  double syncedAnnualPremiumTwd=0, syncedLumpSumTwd=0;
  Future<List<Map<String,dynamic>>> history() async {
    var id=textOf(widget.customer['source_prospect_id']);
    if(id.isEmpty){
      final match=await repo.client.from('prospects').select('id').eq('user_id',repo.uid)
          .eq('converted_customer_id',customerId).limit(2);
      if(match.length==1)id=textOf(match.first['id']);
    }
    if(id.isEmpty && textOf(widget.customer['source_contact_id']).isNotEmpty){
      final p=await repo.prospectBySourceContact(textOf(widget.customer['source_contact_id']));
      id=textOf(p?['id']);
    }
    if(id.isEmpty)return [];
    final list=await repo.engagementLogs(id);
    list.sort((a,b)=>textOf(b['created_at']).compareTo(textOf(a['created_at'])));
    return list;
  }
  Future<void> load() async {
    final request=++detailRevision;
    try {
      final data=await Future.wait<List<Map<String,dynamic>>>([
        repo.client.from('contacts').select('name,category,status').eq('user_id',repo.uid).eq('customer_id',customerId),
        repo.customerPolicies(customerId),repo.followLogs(customerId),history(),
      ]);
      if(!mounted || request!=detailRevision)return;
      final riders=data[1].expand((p)=>(p['policy_riders'] as List).cast<Map<String,dynamic>>()).toList();
      final sums=totals(data[1],riders);
      setState((){
        contacts=data[0];policies=data[1].where((p)=>textOf(p['insurer']).contains('安聯')).toList();policyRiders=riders;logs=data[2];engagementHistory=data[3];
        syncedAnnualPremiumTwd=sums.$1;syncedLumpSumTwd=sums.$2;
        detailReady=true;detailError=null;
      });
    }catch(_){
      if(mounted && request==detailRevision)setState(()=>detailError='客戶資料讀取失敗，請重新整理');
    }
  }
  String formatPremiumTwd(double value)=> 'NTD ${moneyText(value)}';

  Future<void> editEarlier(Map<String,dynamic> row) async {
    final initial=formatDateOnly(row['engaged_on']??row['engaged_at']);
    final date=TextEditingController(text:initial);
    final note=TextEditingController(text:textOf(row['status_note']));
    final content=TextEditingController(text:textOf(row['content']));
    bool busy=false;
    String? error;
    final ok=await showModalBottomSheet<bool>(
      context:context,isScrollControlled:true,useSafeArea:true,isDismissible:false,enableDrag:false,
      builder:(context)=>StatefulBuilder(builder:(context,redraw){
        Future<void> save() async {
          if(busy)return;
          final raw=date.text.trim().replaceAll('/','-').replaceAll('.','-');
          DateTime? day;
          try{day=DateFormat('yyyy-MM-dd').parseStrict(raw);}catch(_){}
          if(day==null || content.text.trim().isEmpty){
            redraw(()=>error=day==null?'請輸入正確的西元日期 YYYY-MM-DD':'請填寫經營內容');
            return;
          }
          redraw((){busy=true;error=null;});
          try{
            final old=DateTime.tryParse(textOf(row['engaged_at']))?.toLocal();
            final time=DateTime(day.year,day.month,day.day,old?.hour??12,old?.minute??0,old?.second??0);
            await repo.client.from('engagement_logs').update({
              'engaged_on':DateFormat('yyyy-MM-dd').format(day),
              if(date.text!=initial)'engaged_at':time.toUtc().toIso8601String(),
              'status_note':note.text.trim().isEmpty?null:note.text.trim(),'content':content.text.trim(),
            }).eq('id',row['id']).eq('user_id',repo.uid).eq('prospect_id',row['prospect_id']).select('id').single();
            Repo.changes++;
            if(context.mounted) Navigator.pop(context,true);
          }catch(_){if(context.mounted)redraw((){busy=false;error='未能儲存，請檢查連線再試';});}
        }
        return PopScope(canPop:!busy,child:AbsorbPointer(absorbing:busy,child:SingleChildScrollView(
          padding:EdgeInsets.fromLTRB(18,16,18,MediaQuery.of(context).viewInsets.bottom+24),
          child:Column(children:[
            addModalHeader(context,'成交前經營紀錄',()=>date.text!=initial || note.text!=textOf(row['status_note']) || content.text!=textOf(row['content'])),
            const SizedBox(height:14),field(date,'經營日期（YYYY-MM-DD）'),
            TextField(controller:note,minLines:1,maxLines:null,decoration:const InputDecoration(labelText:'目前經營狀況')),
            const SizedBox(height:14),
            TextField(controller:content,minLines:5,maxLines:null,decoration:const InputDecoration(labelText:'完整經營內容',alignLabelWithHint:true)),
            if(error!=null)Text(error!,style:const TextStyle(color:Colors.red)),
            const SizedBox(height:14),SizedBox(width:double.infinity,child:FilledButton(onPressed:busy?null:save,child:Text(busy?'儲存中…':'儲存修改'))),
          ]))));
      }));
    if(ok==true && mounted)await load();
  }
  Widget recordTile(Map<String,dynamic> row,{required bool earlier,Widget? menu}){
    final title= textOf(row[earlier?'content':'summary']).replaceAll(RegExp(r'\s+'),' ');
    final label=[formatDateOnly(earlier?(row['engaged_on']??row['engaged_at']):row['contacted_at']),
        textOf(row[earlier?'status_note':'channel'])].where((x)=>x.isNotEmpty).join('  ·  ');
    return SizedBox(height:46+MediaQuery.textScalerOf(context).scale(16)*4,
      child:Card(child:InkWell(borderRadius:BorderRadius.circular(18),
        onTap:()=>earlier?editEarlier(row):editFollowLog(row),
        child:Padding(padding:const EdgeInsets.only(left:14,right:6),
          child:Row(children:[
            Icon(earlier?Icons.handshake_outlined:Icons.history,color:teal,size:20),
            const SizedBox(width:12),
            Expanded(child:Column(mainAxisAlignment:MainAxisAlignment.center,crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(label,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:13,color:teal,height:1.3)),
              const SizedBox(height:4),
              Text(title,maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:16,height:1.35,color:ink)),
            ])),
            menu??IconButton(tooltip:'查看與編輯',onPressed:()=>editEarlier(row),icon:const Icon(Icons.edit_outlined,size:20)),
          ])))));
  }

  DateTime? get customerLastContact {
    final dates = logs
        .map((e) => parseAnyDate(e['contacted_at'] ?? e['created_at']))
        .whereType<DateTime>()
        .toList()
      ..sort((a, b) => b.compareTo(a));
    if (dates.isNotEmpty) return dates.first;
    return parseAnyDate(
      widget.customer['closed_date'] ?? widget.customer['created_at'],
    );
  }

  Widget customerLightCard() {
    final light = customerFollowUpLightFor(customerLastContact);
    final dateText = customerLastContact == null
        ? '尚無聯絡紀錄'
        : DateFormat('yyyy-MM-dd').format(customerLastContact!);
    return Card(
      child: ListTile(
        leading: followUpDot(light, size: 16),
        title: Text(
          customerFollowUpLabel(light),
          style: TextStyle(
            fontWeight: FontWeight.w900,
            color: followUpColor(light),
          ),
        ),
        subtitle: Text('最近聯絡：$dateText'),
      ),
    );
  }

  Future<void> addFollowLog() async {
    final contactedOn = TextEditingController(
      text: DateFormat('yyyy-MM-dd').format(DateTime.now()),
    );
    final summary = TextEditingController();
    String channel = '電話';

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(context).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                addModalHeader(
                  context,
                  '新增聯絡紀錄',
                  () => summary.text.trim().isNotEmpty || channel != '電話',
                ),
                const SizedBox(height: 16),
                field(contactedOn, '聯絡日期（YYYY-MM-DD）'),
                DropdownButtonFormField<String>(
                  initialValue: channel,
                  decoration: const InputDecoration(
                    labelText: '聯絡方式',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: '電話', child: Text('電話')),
                    DropdownMenuItem(value: 'LINE', child: Text('LINE')),
                    DropdownMenuItem(value: '面談', child: Text('面談')),
                    DropdownMenuItem(value: 'Email', child: Text('Email')),
                    DropdownMenuItem(value: '其他', child: Text('其他')),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setSheetState(() => channel = value);
                    }
                  },
                ),
                const SizedBox(height: 12),
                field(summary, '聯絡內容 *', maxLines: 5),
                const SizedBox(height: 6),
                FilledButton.icon(
                  onPressed: () => Navigator.pop(context, true),
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('儲存聯絡紀錄'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (saved != true) return;
    if (summary.text.trim().isEmpty) {
      if (mounted) snack(context, '請輸入聯絡內容');
      return;
    }

    final date = parseFormDate(contactedOn.text);
    if (date == null) {
      if (mounted)
        snack(context, '日期格式請輸入 YYYY-MM-DD 或 YYYY/MM/DD 或 YYYY/MM/DD');
      return;
    }

    try {
      await repo.insert('follow_logs', {
        'customer_id': customerId,
        'channel': channel,
        'summary': summary.text.trim(),
        'contacted_at': DateTime(
          date.year,
          date.month,
          date.day,
          DateTime.now().hour,
          DateTime.now().minute,
          DateTime.now().second,
          DateTime.now().millisecond,
        ).toIso8601String(),
      });
      await load();
      if (mounted) snack(context, '聯絡紀錄已新增');
    } catch (e) {
      if (mounted) snack(context, '聯絡紀錄儲存失敗：$e');
    }
  }

  Future<void> editFollowLog(Map<String, dynamic> row) async {
    final rawDate = textOf(row['contacted_at']);
    final parsed = DateTime.tryParse(rawDate)?.toLocal() ?? DateTime.now();
    final contactedOn = TextEditingController(
      text: DateFormat('yyyy-MM-dd').format(parsed),
    );
    final summary = TextEditingController(text: textOf(row['summary']));
    String channel =
        textOf(row['channel']).isEmpty ? '電話' : textOf(row['channel']);

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(context).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  '修改聯絡紀錄',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 16),
                field(contactedOn, '聯絡日期（YYYY-MM-DD）'),
                DropdownButtonFormField<String>(
                  initialValue: channel,
                  decoration: const InputDecoration(
                    labelText: '聯絡方式',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: '電話', child: Text('電話')),
                    DropdownMenuItem(value: 'LINE', child: Text('LINE')),
                    DropdownMenuItem(value: '面談', child: Text('面談')),
                    DropdownMenuItem(value: 'Email', child: Text('Email')),
                    DropdownMenuItem(value: '其他', child: Text('其他')),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setSheetState(() => channel = value);
                    }
                  },
                ),
                const SizedBox(height: 12),
                field(summary, '聯絡內容 *', maxLines: 5),
                FilledButton.icon(
                  onPressed: () {
                    if (summary.text.trim().isEmpty) {
                      snack(context, '請輸入聯絡內容');
                      return;
                    }
                    if (parseFormDate(contactedOn.text) == null) {
                      snack(context,
                          '日期格式請輸入 YYYY-MM-DD 或 YYYY/MM/DD 或 YYYY/MM/DD');
                      return;
                    }
                    Navigator.pop(context, true);
                  },
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('儲存修改'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (saved != true) return;
    if (summary.text.trim().isEmpty) {
      if (mounted) snack(context, '請輸入聯絡內容');
      return;
    }
    final date = parseFormDate(contactedOn.text);
    if (date == null) {
      if (mounted)
        snack(context, '日期格式請輸入 YYYY-MM-DD 或 YYYY/MM/DD 或 YYYY/MM/DD');
      return;
    }

    try {
      await repo.update('follow_logs', row['id'].toString(), {
        'channel': channel,
        'summary': summary.text.trim(),
        'contacted_at':
            DateTime(date.year, date.month, date.day).toIso8601String(),
      });
      await load();
      if (mounted) snack(context, '聯絡紀錄已修改');
    } catch (e) {
      if (mounted) snack(context, '聯絡紀錄修改失敗：$e');
    }
  }

  Future<void> copyToRecruitment() async {
    final c = detailCustomer;
    try {
      final existing = (await repo.list('recruitments'))
          .where((e) => textOf(e['source_customer_id']) == customerId)
          .toList();
      if (existing.isNotEmpty) {
        if (mounted) snack(context, '這位客戶已經在增員名單中');
        return;
      }
      await repo.insert('recruitments', {
        'name': textOf(c['name']),
        'phone': c['phone'],
        'line_id': c['line_id'],
        'birthday': c['birthday'],
        'occupation': c['occupation'],
        'company': c['company'],
        'family_status': c['family_status'],
        'notes': c['notes'],
        'status': '增員中',
        'source_customer_id': customerId,
        'source_type': '成交客戶',
        'referred_by_name': textOf(c['name']),
      });
      if (mounted) snack(context, '已複製到增員名單，原客戶資料保留');
    } catch (e) {
      if (mounted) snack(context, '複製到增員失敗：$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = detailCustomer;
    return Scaffold(
      appBar: AppBar(
        title: InkWell(onTap:()=>editProfile('name'),child:Text(textOf(c['name']))),
        actions: [
          IconButton(tooltip:'新增待辦或預約',icon:const Icon(Icons.add_task),onPressed:()async{
            if(await editTask(context,customer:customerId)&&context.mounted)snack(context,'已加入工作清單');
          }),
          IconButton(
            tooltip: '重新整理經營紀錄',
            icon: const Icon(Icons.refresh),
            onPressed: load,
          ),
        ],
      ),
      bottomNavigationBar: mainNavigationBar(context, 1),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: addFollowLog,
        icon: const Icon(Icons.add_comment),
        label: const Text('聯絡紀錄'),
      ),
      body: detailError!=null ? Center(child:TextButton(onPressed:load,child:Text(detailError!))) :
        !detailReady ? const Center(child:CircularProgressIndicator()) : RefreshIndicator(
        onRefresh: load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          children: [
            OceanPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text('有效保單  ·  安聯人壽',style:const TextStyle(color:Colors.white70)),
              const SizedBox(height:8),
              if(policyRiders.any(needsRate))const Text('部分附約費率待確認，暫用上次儲存值'),
              Text('年繳  ${formatPremiumTwd(syncedAnnualPremiumTwd)}',style:const TextStyle(fontSize:20,fontWeight:FontWeight.w800)),
              Text('躉繳  ${formatPremiumTwd(syncedLumpSumTwd)}',style:const TextStyle(fontSize:20,fontWeight:FontWeight.w800)),
            ])),
            customerLightCard(),
            Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    Row(children:[
                      const Expanded(child:Text('基本資料',style:TextStyle(fontSize:18,fontWeight:FontWeight.w800))),
                      TextButton(onPressed:()=>editProfile(),child:const Text('全部編輯')),
                    ]),
                    for(final k in labels.keys)
                      if(k!='occupation'||textOf(c[k]).isNotEmpty)profileRow(k),
                  ],
                ),
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.account_tree_outlined),
                title: const Text('推薦樹狀圖',
                    style: TextStyle(fontWeight: FontWeight.w900)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ReferralTreePage(rootCustomer: c),
                  ),
                ),
              ),
            ),
            sectionTitle('九宮格人脈 ${contacts.length} 人'),
            ...contacts.take(5).map(
                  (e) => Card(
                    child: ListTile(
                      title: Text(textOf(e['name'])),
                      subtitle: Text(
                        '${textOf(e['category'])}・${textOf(e['status'])}',
                      ),
                    ),
                  ),
                ),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () async {
                      final before=Repo.changes;
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => CustomerPoliciesPage(customer: c),
                        ),
                      );
                      if(mounted && before!=Repo.changes)await load();
                    },
                    icon: const Icon(Icons.description_outlined),
                    label: Text('保單管理（${policies.length}）'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: copyToRecruitment,
                    icon: const Icon(Icons.group_add_outlined),
                    label: const Text('成交轉增員'),
                  ),
                ),
              ],
            ),
            ...[
              sectionTitle('聯絡紀錄'),
              if (logs.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(18),
                    child: Text('尚無聯絡紀錄'),
                  ),
                ),
              ...logs.map((e)=>recordTile(e,earlier:false,menu:PopupMenuButton<String>(
                onSelected:(v)async{
                  if(v=='edit'){await editFollowLog(e);}else{
                    await confirmDelete(context,()async{await repo.remove('follow_logs',textOf(e['id']));await load();});
                  }
                },itemBuilder:(_)=>const [PopupMenuItem(value:'edit',child:Text('修改')),PopupMenuItem(value:'delete',child:Text('刪除'))]))),
              sectionTitle('成交前經營紀錄 ${engagementHistory.length} 筆'),
              ...engagementHistory.map((e)=>recordTile(e,earlier:true)),
            ],
          ],
        ),
      ),
    );
  }
}
