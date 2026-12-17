import 'package:intl/intl.dart';

double? moneyInput(dynamic x) {
  final raw = (x??'').toString().trim().replaceAll('，',',');
  if(!RegExp(r'^(?:[0-9]+|[0-9]{1,3}(?:,[0-9]{3})+)(?:\.[0-9]+)?$').hasMatch(raw))return null;
  final value=double.tryParse(raw.replaceAll(',',''));
  return value!=null && value.isFinite ? value:null;
}
double numOf(dynamic x)=>moneyInput(x)??0;
String moneyText(num n)=>NumberFormat('#,##0.##','en_US').format(n);
String frequencyOf(Map row)=>(row['payment_frequency']??row['payment_method']??'年繳').toString();
int multiplier(String f)=>const {'半年繳':2,'季繳':4,'月繳':12,'躉繳':0}[f]??1;
double cents(double x)=>(x*100).round()/100;
Map<String,dynamic> premiumValues(double amount,String f,String currency,double rate){
  final n=multiplier(f);
  return {'currency_code':currency,'exchange_rate':rate,'premium_amount':amount,
    'premium_twd':cents(amount*rate),'annual_premium':cents(amount*n),
    'annual_premium_twd':cents(amount*rate*n),'lump_sum_twd':n==0?cents(amount*rate):0.0};
}
double amountOf(Map row){
  final n=multiplier(frequencyOf(row));
  return moneyInput(row['premium_amount'])??(numOf(row['annual_premium'])/(n==0?1:n));
}
double twdOf(Map row,{Map? parent}){
  final policy=parent??row;
  final currency=policy['currency_code']??'TWD';
  final rate=currency=='TWD'?1.0:numOf(policy['exchange_rate']);
  final n=multiplier(frequencyOf(row));
  if(rate>0 && (row['premium_amount']!=null || row['annual_premium']!=null)){
    return cents(amountOf(row)*rate*(n==0?1:n));
  }
  return numOf(row[n==0?'lump_sum_twd':'annual_premium_twd']);
}
(double,double) totals(Iterable<Map<String,dynamic>> policies,Iterable<Map<String,dynamic>> riders){
  final byId=<String,Map<String,dynamic>>{};
  double annual=0,lump=0;
  void add(Map row,Map parent){
    final value=twdOf(row,parent:parent);
    if(frequencyOf(row)=='躉繳'){lump+=value;}else{annual+=value;}
  }
  for(final p in policies){
    if(p['insurer']!=null && !p['insurer'].toString().contains('安聯'))continue;
    if(!['有效',''].contains((p['policy_status']??'').toString().trim()))continue;
    byId[p['id'].toString()]=p;
    add(p,p);
  }
  for(final r in riders){
    final p=byId[r['policy_id']];
    if(p!=null)add(r,p);
  }
  return (cents(annual),cents(lump));
}
