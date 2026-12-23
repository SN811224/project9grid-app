import 'dart:async';
import 'premium_engine.dart';
import 'quote_ui.dart';
import 'rate_books.dart';
import 'rider_pricing.dart';
import '../../core/money.dart';
import '../../core/preferences.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/common_widgets.dart';

import '../../core/data/repo.dart';
import '../../core/utils/text_utils.dart';

Widget occupationClassField(int value, ValueChanged<int> change,{String label='職業等級'}) =>
  Padding(padding:const EdgeInsets.only(bottom:12),child:DropdownButtonFormField<int>(
    key:ValueKey((label,value)),initialValue:value,isExpanded:true,
    decoration:InputDecoration(labelText:label,border:const OutlineInputBorder()),
    items:List.generate(7,(i)=>DropdownMenuItem<int>(value:i,child:Text(i==0?'未設定':'第 $i 類'))),
    onChanged:(v){if(v!=null)change(v);},
  ));

class PoliciesPage extends StatefulWidget {
  const PoliciesPage({super.key});
  @override
  State<PoliciesPage> createState() => _PoliciesPageState();
}

class _PoliciesPageState extends State<PoliciesPage>
    with AutomaticKeepAliveClientMixin {
  final repo = Repo();
  final search = TextEditingController();
  List<Map<String, dynamic>> customers = [];
  List<Map<String, dynamic>> policies = [];
  @override
  bool get wantKeepAlive => true;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final c = await repo.list('customers');
    final p = await repo.policies();
    if (mounted)
      setState(() {
        customers = c;
        policies = p;
      });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final k = search.text.trim().toLowerCase();
    final filtered = customers
        .where((c) => k.isEmpty || textOf(c['name']).toLowerCase().contains(k))
        .toList();
    return Scaffold(
        appBar: AppBar(actions:[rateBookButton(context)],title: const Text('保單管理')),
        body: Column(children: [
          Container(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
              decoration: const BoxDecoration(
                  color: navy,
                  borderRadius:
                      BorderRadius.vertical(bottom: Radius.circular(34))),
              child: TextField(
                  controller: search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                      hintText: '搜尋客戶姓名',
                      prefixIcon: const Icon(Icons.search),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide.none)))),
          Expanded(
              child: filtered.isEmpty
                  ? const Center(child: Text('尚無成交客戶'))
                  : RefreshIndicator(
                      onRefresh: load,
                      child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 18, 16, 100),
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final c = filtered[index];
                            final id = c['id'].toString();
                            final own = policies
                                .where(
                                    (e) => e['customer_id']?.toString() == id)
                                .length;
                            return Card(
                                child: ListTile(
                                    onTap: () async {
                                      await Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                              builder: (_) =>
                                                  CustomerPoliciesPage(
                                                      customer: c)));
                                      await load();
                                    },
                                    leading: const CircleAvatar(
                                        child:
                                            Icon(Icons.folder_copy_outlined)),
                                    title: Text(textOf(c['name']),
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w900)),
                                    subtitle: Text('共 $own 張保單'),
                                    trailing: const Icon(Icons.chevron_right)));
                          }))),
        ]));
  }
}

class CustomerPoliciesPage extends StatefulWidget {
  const CustomerPoliciesPage({super.key, required this.customer, this.initialPolicies});
  final Map<String, dynamic> customer;
  final List<Map<String, dynamic>>? initialPolicies;
  @override
  State<CustomerPoliciesPage> createState() => _CustomerPoliciesPageState();
}

class _CustomerPoliciesPageState extends State<CustomerPoliciesPage> {
  final repo = Repo();
  List<Map<String, dynamic>> rows = [];
  bool loading=true;
  String? loadError;
  int revision=0;
  String get customerId => widget.customer['id'].toString();
  @override
  void initState() {
    super.initState();
    final initial = widget.initialPolicies;
    if (initial == null || initial.any((p) => p['customer_id'].toString() != customerId)) {
      load();
    } else {
      rows = List.of(initial);
      loading = false;
    }
  }

  Future<void> load() async {
    final request=++revision;
    try{
      final data=await repo.customerPolicies(customerId);
      if(mounted && request==revision)setState((){
        rows=data.where((p)=>textOf(p['insurer']).contains('安聯')).toList();
        loading=false;loadError=null;
      });
    }catch(_){if(mounted && request==revision)setState((){loading=false;loadError='保單讀取失敗，請點此重試';});}
  }
  String premiumLabel(String f)=>'${f}保費';
  List<Map<String,dynamic>> attached(Map row)=>(row['policy_riders'] as List).cast<Map<String,dynamic>>();

  Future<void> edit([Map<String, dynamic>? row]) async {
    final product = TextEditingController(text: textOf(row?['product_name']));
    final quote=QuoteInput(widget.customer,row,repo);
    final customerJob=(widget.customer['occupation_class'] as int?)??0;
    final savedJob=(row?['occupation_class'] as int?)??0;
    final sameJob=quote.same && savedJob>0 ? savedJob : customerJob;
    int otherJob=quote.same ? 0 : savedJob;
    final initialJob=quote.same ? sameJob : otherJob;
    int policyJob=initialJob;
    bool manualProduct=product.text.isNotEmpty&&!agencyMain.containsValue(product.text)&&!olderMain.containsValue(product.text);
    const insurer='安聯人壽';
    String frequency = textOf(row?['payment_frequency']).isNotEmpty
        ? textOf(row?['payment_frequency'])
        : (textOf(row?['payment_method']).isNotEmpty
            ? textOf(row?['payment_method'])
            : '年繳');

    String policyStatus = textOf(row?['policy_status']).isNotEmpty
        ? textOf(row?['policy_status'])
        : '有效';
    String currencyCode = textOf(row?['currency_code']).isNotEmpty
        ? textOf(row?['currency_code'])
        : 'TWD';

    final exchangeRate = TextEditingController(
      text: textOf(row?['exchange_rate']).isNotEmpty
          ? textOf(row?['exchange_rate'])
          : '1',
    );

    final premium = TextEditingController(
        text: textOf(row?['premium_amount']).isNotEmpty
            ? textOf(row?['premium_amount'])
            : textOf(row?['annual_premium']));
    final coverage =
        TextEditingController(text: textOf(row?['coverage_amount']));
    final effective =
        TextEditingController(text: textOf(row?['effective_date']));
    final years=TextEditingController(text:textOf(row?['payment_years']));
    final maturity = TextEditingController(text: textOf(row?['maturity_date']));
    final notes = TextEditingController(text: textOf(row?['notes']));
    bool ridersContinue = row?['riders_continue_after_maturity'] == true;

    final existingRiders=row==null?<Map<String,dynamic>>[]:attached(row);
    final riderForms = <Map<String, dynamic>>[];
    for (final r in existingRiders) {
      riderForms.add({
        'id':r['id'],
        'name': TextEditingController(text: textOf(r['name'])),
        'coverage': TextEditingController(text: textOf(r['coverage_amount'])),
        'frequency': textOf(r['payment_frequency']).isEmpty
            ? '年繳'
            : textOf(r['payment_frequency']),
        'premium': TextEditingController(text: textOf(r['premium_amount'])),
        'paymentTerm': TextEditingController(text: textOf(r['payment_term'])),
        'maturity': TextEditingController(text: textOf(r['maturity_date'])),
        'notes': TextEditingController(text: textOf(r['notes'])),
      });
      initPricing(riderForms.last,r['pricing_spec'] as Map?,effective.text);
      final form=riderForms.last;
      if(byJob(val(form,'name'))){
        // Keep only actual rider-specific overrides independent of the policy.
        form['jobFixed']=form['jobFixed']==true && form['job']!=0 && form['job']!=policyJob;
        if(form['jobFixed']!=true)form['job']=policyJob;
      }
    }

    void applyJob(int value){
      policyJob=value;
      for(final form in riderForms){
        if(form['jobFixed']!=true && byJob(val(form,'name')))form['job']=value;
      }
    }

    bool autoMain=row==null;
    String mainCode(){
      if(currencyCode!='TWD'||frequency=='躉繳')return '';
      final name=product.text.trim().toUpperCase().replaceAll('（','(').replaceAll('）',')');
      for(final code in ['NH10','ND10','WDL']){
        final title=agencyMain[code]!;
        for(final alias in [code,if(code!='WDL') '${code}0']){
          if(name==title||name==alias||name=='$title($alias)')return code;
        }
      }
      return '';
    }
    bool automatic()=>autoMain&&mainCode().isNotEmpty;
    Future<double> mainAmount() async {
      final code=mainCode();
      final cover=moneyInput(coverage.text);
      if(cover==null||cover<=0)throw const FormatException('請輸入主約保額（元）');
      final start=policyDate(effective.text);
      if(start==null)throw const FormatException('請先填寫生效日');
      final age=issueAge(quote.insuredBirth.text,start);
      final sex=quote.insuredSex;
      final freq=frequency;
      final term=int.tryParse(years.text.trim());
      if(term==null||!(code=='WDL'?[10,15,20]:[10]).contains(term)){
        throw FormatException(code=='WDL'?'請填寫 10、15 或 20 年期':'請確認為 10 年期並填寫年期');
      }
      if(!quote.cache.containsKey(code)){
        final data=await repo.client.from('agency_rate_books').select('code,snapshot,sheets')
          .eq('owner_id',repo.uid).eq('code',code).order('snapshot',ascending:false).limit(1);
        if(data.isEmpty)throw const FormatException('找不到主約費率，請改為手動輸入');
        quote.cache[code]=data.first;
      }
      return periodAmount(fromBook(quote.cache[code]!,code,age,sex,0,term,cover,false),freq);
    }

    String? policyId=row?['id']?.toString();
    bool busy=false;
    String? error;
    Future<void> save(BuildContext context,StateSetter redraw,{bool preview=false}) async {
      if(busy)return;
      final rate=currencyCode=='TWD'?1.0:moneyInput(exchangeRate.text);
      double? calculatedAmount=moneyInput(premium.text);
      void warn(String msg)=>redraw((){busy=false;error=msg;});
      final term=int.tryParse(years.text.trim());
      if(frequency!='躉繳'&&years.text.trim().isNotEmpty&&(term==null||term<1||term>150)){warn('請核對主約繳費年期');return;}
      final start=policyDate(effective.text),end=policyDate(maturity.text);
      if((effective.text.trim().isNotEmpty&&start==null)||(maturity.text.trim().isNotEmpty&&end==null)||(start!=null&&end!=null&&!end.isAfter(start))){warn('請核對生效日及滿期日');return;}
      if(product.text.trim().isEmpty){warn('請填寫商品名稱');return;}
      if(rate==null || rate<=0 || (currencyCode=='USD' && rate<=1)){warn('請填寫每 1 $currencyCode 可換得的新台幣金額');return;}
      if(automatic()){
        redraw((){busy=true;error=null;});
        try{
          calculatedAmount=await mainAmount();
        }on FormatException catch(e){
          if(context.mounted)warn(e.message);
          return;
        }catch(_){
          if(context.mounted)warn('無法讀取主約費率，請確認連線或手動輸入');
          return;
        }
        if(!context.mounted)return;
      }
      final amount=calculatedAmount;
      if(amount==null || (coverage.text.trim().isNotEmpty && moneyInput(coverage.text)==null)){warn('請檢查主約保費及保額，金額不可為負數');return;}
      redraw((){busy=true;error=null;});
      late List<Map<String,dynamic>?> specs;
      try {
        specs=await quote.generate(riderForms,currencyCode,frequency,amount,effective.text, mainTerm:frequency=='躉繳'?'':years.text.trim());
      } on FormatException catch(e) {
        if(context.mounted)warn(e.message);
        return;
      } catch(_) {
        if(context.mounted)warn('無法讀取適用費率，請檢查連線與欄位，或改用手動輸入。');
        return;
      }
      if(!context.mounted)return;
      final riders=<Map<String,dynamic>>[];
      for(final r in riderForms){
        String v(String key)=>(r[key] as TextEditingController).text.trim();
        double? ra=moneyInput(v('premium'));
        final spec=specs[riders.length];
        double? basis;
        if(spec!=null){
          if(spec['bases'] is List){
            final y=elapsedYears(rateDate(spec['start'])!,taiwanToday());
            if(y>=0&&y<spec['bases'].length)basis=moneyInput(spec['bases'][y]);
          }
          final result=quoteRider(spec,numOf(v('coverage')));
          ra=result.price;
          if(ra==null){warn("附約 ${riders.length+1} · ${result.label}");return;}
          if(taiwanToday().isBefore(rateDate(spec['start'])!)){
            warn('尚未生效的附約，請先用手動方式記錄保費');return;
          }
        }
        if(v('name').isEmpty || ra==null || (basis==null && v('coverage').isNotEmpty && moneyInput(v('coverage'))==null)){
          warn('請檢查每筆附約的名稱、保費和保額。免繳保費請填 0');return;
        }
        riders.add({
          if(r['id']!=null)'id':r['id'],
          'pricing_spec':r['exclude']==true?{if(spec==null)'mode':'manual',...?spec,'exclude':true}:spec,
          'name':v('name'),'coverage_amount':basis??numOf(v('coverage')),
          'payment_frequency':r['frequency'],
          ...premiumValues(ra,r['frequency'] as String,currencyCode,rate),
          'payment_term':blank(v('paymentTerm')),'maturity_date':blank(v('maturity')),'notes':blank(v('notes')),
        });
      }
      final values=<String,dynamic>{
        'occupation_class':policyJob==0?null:policyJob,'customer_id':customerId,'product_name':product.text.trim(),'insurer':insurer,
        'payment_frequency':frequency,'payment_method':frequency,'policy_status':policyStatus,
        ...premiumValues(amount,frequency,currencyCode,rate),
        'coverage_amount':numOf(coverage.text),'effective_date':policyDate(effective.text)?.toIso8601String().split('T').first??blank(effective.text),
        'quote_profile':quote.values(),'insured_name':blank(quote.insuredName.text),
        'payment_years':frequency=='躉繳'?null:term,
        'maturity_date':end?.toIso8601String().split('T').first,'riders_continue_after_maturity':ridersContinue,'notes':blank(notes.text)
      };
      if(preview){
        redraw(()=>busy=false);
        final lines=[values,...riders];
        double regular=0,lump=0;
        for(final line in lines){
          final n=multiplier(frequencyOf(line));
          if(n==0){lump+=amountOf(line);}else{regular+=amountOf(line)*n;}
        }

        await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(
          title:const Text('本期保費試算'),scrollable:true,
          content:Text([
            '$currencyCode\n年繳換算 ${moneyText(regular)} · 躉繳 ${moneyText(lump)}',

            '主約 · $frequency ${moneyText(amount)}',
            for(final r in riders)riderLine(r,currencyCode),
            '本次尚未儲存。分期保費為逐筆估算。實際保費以安聯通知為準。',
          ].join('\n\n')),
          actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('返回編輯'))],
        ));
        return;
      }
      bool masterSaved=false;
      try{
        if(policyId==null){
          final created=await repo.insertReturning('policies',values);
          policyId=textOf(created['id']);
        }else{
          await repo.client.from('policies').update(values).eq('id',policyId!).eq('user_id',repo.uid).select('id').single();
        }
        masterSaved=true;
        final keep=<String>{};
        for(int i=0;i<riders.length;i++){
          final data={...riders[i],'policy_id':policyId!};
          final id=data.remove('id');
          if(id==null){
            final saved=await repo.insertReturning('policy_riders',data);
            riderForms[i]['id']=saved['id'];
          }else{
            await repo.client.from('policy_riders').update(data).eq('id',id).eq('policy_id',policyId!).eq('user_id',repo.uid).select('id').single();
          }
          keep.add(textOf(riderForms[i]['id']));
        }
        final removed=existingRiders.map((r)=>textOf(r['id'])).where((id)=>!keep.contains(id)).toList();
        if(removed.isNotEmpty)await repo.client.from('policy_riders').delete()
          .eq('user_id',repo.uid).eq('policy_id',policyId!).inFilter('id',removed);
        Repo.changes++;
        if(context.mounted)Navigator.pop(context,true);
      }catch(_){
        if(context.mounted)redraw((){
          busy=false;error=masterSaved?'主約已儲存，附約未全部完成。請檢查金額及日期後重試。':'無法確認儲存結果，請檢查連線、金額及日期。';
        });
      }
    }
    final saved = await showModalBottomSheet<bool>(
        isDismissible:false,enableDrag:false,
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (context) => StatefulBuilder(
            builder: (context, setSheet) => PopScope(canPop:!busy,child:AbsorbPointer(absorbing:busy,child:Padding(
                padding: EdgeInsets.fromLTRB(
            14, 16, 14, MediaQuery.of(context).viewInsets.bottom + MediaQuery.of(context).padding.bottom + 10),
            child: Column(mainAxisSize:MainAxisSize.min,children:[
              Flexible(child:SingleChildScrollView(
                    child: Column(children: [
                  if (row == null)
                    addModalHeader(
                      context,
                      '新增保單｜${textOf(widget.customer['name'])}',
                      () =>
                          [
                            if(policyJob!=initialJob)policyJob.toString(),
                            product.text,
                            premium.text,
                            coverage.text,
                            effective.text,
                            maturity.text,years.text,
                            notes.text
                          ].any((e) => e.trim().isNotEmpty) ||
                          quote.dirty || riderForms.isNotEmpty,
                    )
                  else
                    addModalHeader(context,'編輯保單',()=>true),
                  const SizedBox(height: 18),
                  InkWell(onTap:()async{
                    final name=await chooseAgency(context,main:true);
                    if(name!=null&&context.mounted)setSheet((){product.text=name;manualProduct=false;});
                  },child:InputDecorator(
                    isEmpty:product.text.isEmpty||manualProduct,
                    decoration:const InputDecoration(labelText:'主約商品 *',floatingLabelBehavior:FloatingLabelBehavior.always,border:OutlineInputBorder(),suffixIcon:Icon(Icons.arrow_drop_down)),
                    child:Text(product.text.isEmpty||manualProduct?'選擇安聯主約或搜尋代碼':product.text),
                  )),
                  if(!manualProduct)Align(alignment:Alignment.centerRight,child:TextButton.icon(
                    onPressed:()=>setSheet(()=>manualProduct=true),
                    icon:const Icon(Icons.edit_outlined,size:17),label:const Text('手動輸入或補充型別'))),
                  if(manualProduct)const SizedBox(height:12),
                  if(manualProduct)field(product,'主約 / 商品名稱 *'),
                  quote.panel(setSheet,frequency,onSameChanged:(same){
                    applyJob(same?sameJob:otherJob);
                  }),
                  if(!quote.same)
                    occupationClassField(policyJob,(v)=>setSheet((){
                      otherJob=v;
                      applyJob(v);
                    }),label:'被保險人職業等級')
                  else if(policyJob>0 && policyJob!=customerJob)
                    Text('沿用本保單核定職業等級　第 $policyJob 類')
                  else if(policyJob==0 && riderForms.any((r)=>r['book']==true && byJob(val(r,'name'))))
                    const Text('請先在客戶資料設定職業等級，再試算傷害附約。'),
                  const ListTile(leading:Icon(Icons.verified_outlined),title:Text('安聯人壽'),subtitle:Text('附約沿用主約幣別及匯率')),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: currencyCode,
                    decoration: const InputDecoration(
                      labelText: '幣別',
                      border: OutlineInputBorder(),
                    ),
                    items: const ['TWD', 'USD', 'AUD', 'JPY', 'EUR']
                        .map(
                          (e) => DropdownMenuItem<String>(
                            value: e,
                            child: Text(e),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      setSheet(() {
                        if(currencyCode!=v)exchangeRate.text=v=='TWD'?'1':'';
                        currencyCode=v;
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: exchangeRate,
                    enabled: currencyCode != 'TWD',
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: currencyCode == 'TWD'
                          ? '匯率（TWD 固定 1）'
                          : '匯率（1 $currencyCode = ? TWD）',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                      initialValue: frequency,
                      decoration: const InputDecoration(
                          labelText: '主約繳費方式', border: OutlineInputBorder()),
                      items: const ['年繳', '半年繳', '季繳', '月繳', '躉繳']
                          .map(
                              (e) => DropdownMenuItem(value: e, child: Text(e)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setSheet(() => frequency = v);
                      }),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: policyStatus,
                    decoration: const InputDecoration(
                      labelText: '保單狀態',
                      border: OutlineInputBorder(),
                    ),
                    items: const ['有效', '失效', '解約', '滿期']
                        .map(
                          (e) => DropdownMenuItem(
                            value: e,
                            child: Text(e),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setSheet(() => policyStatus = v);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  field(coverage, '主約保額（$currencyCode）', keyboardType: const TextInputType.numberWithOptions(decimal:true)),
                  field(effective, '生效日（YYYY-MM-DD）'),
                  if(frequency!='躉繳') field(years,'主約繳費年期（年）',keyboardType:TextInputType.number),
                  ListenableBuilder(listenable:Listenable.merge([product,coverage,effective,years,quote.insuredBirth]),
                    builder:(_,__)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                      if(mainCode().isNotEmpty)...[
                        SwitchListTile(contentPadding:EdgeInsets.zero,value:autoMain,
                          title:const Text('按投保年齡試算主約保費'),
                          subtitle:const Text('新契約標準費率，折扣、加費或續保請核對實繳金額'),
                          onChanged:(v)=>setSheet(()=>autoMain=v)),
                        _LivePremium(calculate:()async{
                          final price=await mainAmount();
                          return '預估$frequency保費  $currencyCode ${moneyText(price)}${automatic()?'':'（僅供比對）'}';
                        }),
                      ]else if(product.text.trim().isNotEmpty)
                        const Text('此商品或繳別請依保單輸入實際保費。'),
                      if(!automatic())...[
                  field(premium, '${premiumLabel(frequency)}（$currencyCode）',
                      keyboardType: const TextInputType.numberWithOptions(decimal:true)),
                  AnimatedBuilder(animation:Listenable.merge([premium,exchangeRate]),builder:(_,child){
                    final rate=currencyCode=='TWD'?1.0:numOf(exchangeRate.text);
                    final n=multiplier(frequency);
                    return Padding(padding:const EdgeInsets.only(bottom:12),child:OceanPanel(child:
                      Text(rate<=0 || (currencyCode=='USD' && rate<=1)?'請先輸入匯率':
                      '主約${n==0?'躉繳':'年繳換算'}  NTD ${moneyText(numOf(premium.text)*rate*(n==0?1:n))}')));
                  }),
                      ],
                    ])),
                  field(maturity, '主約滿期日（YYYY-MM-DD）'),
                  SwitchListTile(
                    value: ridersContinue,
                    onChanged: (v) => setSheet(() => ridersContinue = v),
                    title: const Text('主約滿期後，仍有附約需要繳費'),
                    contentPadding: EdgeInsets.zero,
                  ),

                  const Divider(height: 30),
                  const Align(alignment: Alignment.centerLeft, child: Text('附約',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900))),

                  const SizedBox(height: 8),
                  if (riderForms.isEmpty)
                    const Align(
                        alignment: Alignment.centerLeft, child: Text('目前沒有附約')),
                  ...List.generate(riderForms.length, (i) {
                    final r = riderForms[i];
                    final rf = r['frequency'] as String;
                    final c=itemCode(val(r,'name'));
                    final useBook=r['book']==true;
                    final isWaiver=useBook&&waivers.contains(c);
                    final open = r['open'] as bool? ?? (r['id']==null);
                    final name = val(r,'name');
                    return Card(
                      key: (r['cardKey'] as Key?) ?? ObjectKey(r),
                      margin: const EdgeInsets.only(bottom:16),
                      color: Colors.white, elevation:0, clipBehavior:Clip.antiAlias,
                      shape: RoundedRectangleBorder(borderRadius:BorderRadius.circular(16),
                        side:BorderSide(color:open?const Color(0xff348479):const Color(0xffbed4dc))),
                      child: Column(children:[
                        Material(color:open?const Color(0xffdef2ee):const Color(0xffedf5f8),
                          child:ListTile(
                            contentPadding:const EdgeInsets.symmetric(horizontal:12),
                            leading:CircleAvatar(radius:16,backgroundColor:const Color(0xff18536a),
                              child:Text('${i+1}',style:const TextStyle(color:Colors.white,fontSize:14))),
                            title:Text(name.isEmpty?'新增附約':name,style:const TextStyle(fontWeight:FontWeight.w800)),
                            subtitle:open?null:Text([
                              if(val(r,'coverage').isNotEmpty) '保額／份數 ${val(r,'coverage')}',
                              if(!useBook && r['auto']!=true && val(r,'premium').isNotEmpty) '$rf $currencyCode ${val(r,'premium')}',
                            ].join('  ·  ')),
                            trailing:Icon(open?Icons.expand_less:Icons.expand_more),
                            onTap:()=>setSheet(()=>r['open']=!open),
                          )),
                        if(open) Padding(padding:const EdgeInsets.all(14),child:Column(children:[
                          Row(children:[
                            Expanded(child:TextButton.icon(onPressed:()=>chooseRider(context,r,setSheet,policyJob),
                              icon:const Icon(Icons.search),label:const Text('選擇安聯附約'))),
                            IconButton(tooltip:'移除附約',onPressed:()=>setSheet(()=>riderForms.removeAt(i)),
                              icon:const Icon(Icons.delete_outline)),
                          ]),
                            if(useBook && c.isNotEmpty)Text("$c · ${val(r,'name')}",style:const TextStyle(fontWeight:FontWeight.w700))
                            else field(r['name'] as TextEditingController, '附約名稱 *'),
                            if(!isWaiver)...[
                            Align(alignment:Alignment.centerRight,child:TextButton.icon(onPressed:()=>unitsDialog(context,r),icon:const Icon(Icons.calculate_outlined),label:const Text('單位數 × 每單位保額'))),
                            field(
                                r['coverage'] as TextEditingController, useBook?'附約保額（元）':'附約保額／份數',
                                keyboardType: const TextInputType.numberWithOptions(decimal:true)),
                            ]else const SizedBox(height:12),
                            if(useBook || r['auto']==true)
                              ListenableBuilder(
                                listenable:Listenable.merge([
                                  effective,years,quote.insuredBirth,
                                  if(isWaiver)...[product,coverage,premium,quote.ownerBirth,quote.annualBase],
                                  for(final form in (isWaiver?riderForms:[r]))
                                    ...form.values.whereType<TextEditingController>(),
                                ]),
                                builder:(_,__)=>_LivePremium(calculate:() async {
                                  final cover=moneyInput(val(r,'coverage'));
                                  if(!isWaiver && (cover==null || cover<=0))return '輸入保額後顯示$rf保費';
                                  final main=isWaiver&&automatic()?await mainAmount():moneyInput(premium.text);
                                  if(isWaiver && main==null)return '請先填寫主約保費';
                                  final forms=isWaiver?List.of(riderForms):[r];
                                  final specs=await quote.generate(forms,currencyCode,frequency,main??0.0,effective.text,
                                    mainTerm:frequency=='躉繳'?'':years.text.trim());
                                  final spec=specs[forms.indexOf(r)];
                                  if(spec==null)return '請確認費率設定';
                                  final result=quoteRider(spec,cover??0.0);
                                  final price=result.price;
                                  if(price==null)return result.label;
                                  if(spec['mode']=='book'){
                                    final prices=spec['prices'] as List;
                                    final y=elapsedYears(rateDate(spec['start'])!,taiwanToday());
                                    if(y>=prices.length)return result.label;
                                    final i=y<0?0:y;
                                    final next=i+1<prices.length?moneyInput(prices[i+1]):null;
                                    final tag=spec['estimate']==true?'案例推估':'標準試算';
                                    return '$tag · 第 ${i+1} 年 $rf $currencyCode ${moneyText(numOf(prices[i]))}'
                                      '${next==null?'':'\n次年 $rf $currencyCode ${moneyText(next)}'}';
                                  }
                                  return '預估$rf保費   $currencyCode ${moneyText(price)}';
                                }),
                              ),
                            DropdownButtonFormField<String>(
                                initialValue: rf,
                                decoration: const InputDecoration(
                                    labelText: '附約繳費方式',
                                    border: OutlineInputBorder()),
                                items: const ['年繳', '半年繳', '季繳', '月繳', '躉繳']
                                    .map((e) => DropdownMenuItem(
                                        value: e, child: Text(e)))
                                    .toList(),
                                onChanged: (v) {
                                  if (v != null)
                                    setSheet(() => r['frequency'] = v);
                                }),
                            const SizedBox(height: 12),
                            quote.mode(r,setSheet, policyJob:policyJob),
                            if(!useBook)PricingFields(row:r,currency:currencyCode,redraw:setSheet),
                            if(useBook && termRated.contains(c) && val(r,'paymentTerm').isEmpty)
                              const Text('試算沿用主約繳費年期。若年期不同，請關閉費率庫，改填實際保費。'),

                        ])),
                      ]),
                    );
                  }),
                ]))),
                if(error!=null)Text(error!,style:const TextStyle(color:Colors.red)),
                const SizedBox(height:8),
                Row(children:[
                  Expanded(flex:4,child:FilledButton.icon(
                    style:FilledButton.styleFrom(backgroundColor:const Color(0xff00786d),padding:const EdgeInsets.symmetric(horizontal:4),minimumSize:const Size(0,48)),
                        onPressed: () {
                        FocusScope.of(context).unfocus();
                        final key = GlobalKey();
                        setSheet(() {riderForms.add({
                          'cardKey': key,
                              'name': TextEditingController(),
                              'coverage': TextEditingController(),
                              'frequency': frequency=='躉繳'?'年繳':frequency,
                              'premium': TextEditingController(),
                              'paymentTerm': TextEditingController(),
                              'maturity': TextEditingController(),
                              'notes': TextEditingController(),
                            });initPricing(riderForms.last,null,effective.text);});
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          final target = key.currentContext;
                          if (target != null && target.mounted) {
                            Scrollable.ensureVisible(target, alignment: 0,
                              duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
                          }
                        });
                      },
                    icon:const Icon(Icons.add,size:18),
                    label:const FittedBox(child:Text('新增附約')))),
                  const SizedBox(width:6),
                  Expanded(flex:2,child:OutlinedButton(
                    style:OutlinedButton.styleFrom(padding:EdgeInsets.zero,minimumSize:const Size(0,48)),
                    onPressed:busy?null:()=>save(context,setSheet,preview:true),child:const Text('試算'))),
                  const SizedBox(width:6),
                  Expanded(flex:4,child:FilledButton(
                    style:FilledButton.styleFrom(padding:const EdgeInsets.symmetric(horizontal:4),minimumSize:const Size(0,48)),
                    onPressed:busy?null:()=>save(context,setSheet),child:FittedBox(child:Text(busy?'儲存中…':'儲存保單')))),
                ]),
              ]))))));
    if((saved==true || policyId!=null) && mounted)await load();
  }

  @override
  Widget build(BuildContext context) {
    final sum=totals(rows,rows.expand((r)=>attached(r)));
    return Scaffold(
        appBar: AppBar(actions:[
          IconButton(tooltip: '重新整理保單', onPressed: loading ? null : load,
            icon: const Icon(Icons.refresh_rounded)),
          rateBookButton(context),
        ],title: Text('${textOf(widget.customer['name'])}｜保單')),
        floatingActionButton: FloatingActionButton.extended(
            onPressed: () => edit(),
            icon: const Icon(Icons.add),
            label: const Text('新增保單')),
        body: loading?const Center(child:CircularProgressIndicator()):
          loadError!=null?Center(child:TextButton(onPressed:load,child:Text(loadError!))):rows.isEmpty
            ? const Center(child: Text('這位客戶尚無保單'))
            : RefreshIndicator(
                onRefresh: load,
                child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                    itemCount: rows.length+1,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      if(index==0)return OceanPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                        const Text('安聯人壽  ·  有效主附約合計'),
                        if(rows.expand((r)=>attached(r)).any(needsRate))const Text('部分附約缺本期費率，暫用上次儲存值'),
                        if(rows.expand((r)=>attached(r)).any((r)=>r['pricing_spec']!=null))const Text('含按已輸入費率試算的附約，請以繳費通知為準'),
                        const SizedBox(height:8),
                        Text('年繳  NTD ${moneyText(sum.$1)}',style:const TextStyle(fontSize:20,fontWeight:FontWeight.w800)),
                        Text('躉繳  NTD ${moneyText(sum.$2)}',style:const TextStyle(fontSize:20,fontWeight:FontWeight.w800)),
                      ]));
                      final row=rows[index-1];
                      final f=frequencyOf(row),code=textOf(row['currency_code']).isEmpty?'TWD':textOf(row['currency_code']);
                      final riderCount=attached(row).length;
                      final subtotal=totals([row],attached(row));
                            return Card(
                                child: ListTile(
                                    onTap: () => edit(row),

                                    title: Text(textOf(row['product_name']),
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w900)),
              subtitle:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
                const SizedBox(height:4),
                Wrap(spacing:14,children:[
                  Text('主約保額 $code ${moneyText(numOf(row['coverage_amount']))}'),
                  Text('主約${premiumLabel(f)} $code ${moneyText(amountOf(row))}'),
                  if(textOf(row['policy_status'])!='有效')Text(textOf(row['policy_status'])),
                ]),
                const SizedBox(height:8),
                DefaultTextStyle.merge(style:const TextStyle(color:Color(0xff006e63),fontWeight:FontWeight.w800),
                  child:Wrap(spacing:14,children:[
                    Text('附約 $riderCount 筆'),
                    Text('年繳合計 NTD ${moneyText(subtotal.$1)}'),
                    if(subtotal.$2>0)Text('躉繳合計 NTD ${moneyText(subtotal.$2)}'),
                  ])),
              ]),
                                    trailing: PopupMenuButton<String>(
                                        onSelected: (v) async {
                                          if (v == 'edit')
                                            await edit(row);
                                          else
                                            await confirmDelete(context,
                                                () async {
                                              await repo.remove('policies',
                                                  row['id'].toString());
                                              await load();
                                            });
                                        },
                                        itemBuilder: (_) => const [
                                              PopupMenuItem(
                                                  value: 'edit',
                                                  child: Text('編輯主約 / 附約')),
                                              PopupMenuItem(
                                                  value: 'delete',
                                                  child: Text('刪除'))
                                            ])));
                    })));
  }
}

class _LivePremium extends StatefulWidget {
  const _LivePremium({required this.calculate});
  final Future<String> Function() calculate;
  @override
  State<_LivePremium> createState()=>_LivePremiumState();
}

class _LivePremiumState extends State<_LivePremium> {
  Timer? timer;
  int revision=0;
  String message='';
  @override
  void initState(){
    super.initState();
    schedule();
  }
  @override
  void didUpdateWidget(_LivePremium old){
    super.didUpdateWidget(old);
    schedule();
  }
  void schedule(){
    timer?.cancel();
    final request=++revision;
    message='試算中…';
    timer=Timer(const Duration(milliseconds:80),() async {
      String next;
      try {
        next=await widget.calculate();
      } on FormatException catch(e){
        next=e.message.replaceFirst(RegExp(r'^附約 [0-9]+ '),'');
      } catch(_){
        next='無法試算，請檢查連線或費率設定';
      }
      if(mounted && request==revision)setState(()=>message=next);
    });
  }
  @override
  void dispose(){
    timer?.cancel();
    super.dispose();
  }
  @override
  Widget build(BuildContext context)=>Container(
    width:double.infinity,
    margin:const EdgeInsets.only(bottom:16),
    padding:const EdgeInsets.all(12),
    decoration:BoxDecoration(color:const Color(0xffdef2ee),borderRadius:BorderRadius.circular(12)),
    child:Semantics(liveRegion:true,child:Text(message,style:const TextStyle(
      color:Color(0xff006558),fontSize:16,fontWeight:FontWeight.w800))),
  );
}
