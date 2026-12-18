import '../../core/black_diamond.dart';
import '../../core/preferences.dart';
import 'package:flutter/material.dart';

import 'gift_repository.dart';

class GiftDeliveryProgressPage extends StatefulWidget {
  const GiftDeliveryProgressPage({
    super.key,
    required this.personType,
    required this.title,
  });

  final String personType;
  final String title;

  @override
  State<GiftDeliveryProgressPage> createState() =>
      _GiftDeliveryProgressPageState();
}

class _GiftDeliveryProgressPageState extends State<GiftDeliveryProgressPage> {
  final GiftRepository repo = GiftRepository();

  String query='';
  bool pendingOnly=false;
  String phase='全部';
  static const colors=<String,Color>{
    '未聯絡':Color(0xFFAD303B),'經營中':Color(0xFF15589B),'待成交':Color(0xFF935000),
  };
  bool loading = true;
  String? error;

  List<Map<String, dynamic>> people = [];
  Map<String, GiftDeliveryRecord> records = {};

  bool get isCustomer => widget.personType == 'customer';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (mounted) {
      setState(() {
        loading = true;
        error = null;
      });
    }

    try {
      final (loadedPeople,loadedRecords)=await (
        isCustomer?repo.customerGiftRecipients():repo.prospectGiftRecipients(),
        repo.giftDeliveryMap(widget.personType)).wait;
      if (!mounted) return;

      setState(() {
        people = loadedPeople;
        records = loadedRecords;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  bool delivered(String personId) {
    return records[personId]?.delivered == true;
  }

  int get deliveredCount {
    return people.where((person) {
      final id = person['person_id']?.toString() ?? '';
      return delivered(id);
    }).length;
  }

  Future<void> toggleDelivered(
    Map<String, dynamic> person,
    bool value,
  ) async {
    final id = person['person_id']?.toString() ?? '';
    if (id.isEmpty) return;

    // 先立即更新畫面，不等待網路回傳。
    final previous = records[id];

    setState(() {
      records[id] = GiftDeliveryRecord(
        personType: widget.personType,
        personId: id,
        delivered: value,
        deliveredAt: value ? DateTime.now() : null,
      );
    });

    try {
      await repo.setGiftDelivered(
        personType: widget.personType,
        personId: id,
        delivered: value,
      );
    } catch (e) {
      // 儲存失敗才還原原本狀態。
      if (!mounted) return;

      setState(() {
        if (previous == null) {
          records.remove(id);
        } else {
          records[id] = previous;
        }
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('儲存失敗：$e')),
      );
    }
  }

  Future<void> resetProgress() async {
    if (people.isEmpty) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('重設送禮進度'),
          content: Text(
            '確定要清除「${widget.title}」目前所有已送禮勾選嗎？\n\n'
            '客戶與經營資料不會被刪除。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('全部清除'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    try {
      await repo.resetGiftDeliveries(widget.personType);
      await load();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已重設本次送禮進度')),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('重設失敗：$e')),
      );
    }
  }

  Widget statusBadge(Map<String, dynamic> person) {
    final label = isCustomer
        ? (person['tier_name']?.toString() ?? '')
        : (person['status']?.toString() ?? '經營中');

    if (label.isEmpty) return const SizedBox.shrink();
    if(isCustomer && GiftPalette.byName.containsKey(label))return GiftBadge(label);
    final color=colors[label]??ink;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha:.11),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        label,
        style: TextStyle(color:color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible=people.where((p)=>(isCustomer || phase=='全部' || p['status']==phase) && (!pendingOnly || !delivered(p['person_id'].toString())) &&
        p['name'].toString().toLowerCase().contains(query)).toList();
    final total = people.length;
    final done = deliveredCount;
    final progress = total == 0 ? 0.0 : done / total;

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text(
          widget.title,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          TextButton.icon(
            onPressed: resetProgress,
            icon: const Icon(Icons.restart_alt_rounded),
            label: const Text(
              '重設',
              style: TextStyle(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: load,
        child: CustomScrollView(physics:const AlwaysScrollableScrollPhysics(),
          slivers:[SliverPadding(padding:const EdgeInsets.fromLTRB(20,16,20,0),
            sliver:SliverList.list(
          children: [
            OceanPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text('已送 $done / $total 人  ·  待送 ${total-done} 人',style:const TextStyle(fontSize:18,fontWeight:FontWeight.w800)),
              const SizedBox(height:12),
              LinearProgressIndicator(value:progress,minHeight:7,color:const Color(0xFF82E6D0),backgroundColor:Colors.white24),
            ])),
            const SizedBox(height:14),
            TextField(decoration:const InputDecoration(hintText:'搜尋姓名',prefixIcon:Icon(Icons.search)),
              onChanged:(v)=>setState(()=>query=v.trim().toLowerCase())),
            if(!isCustomer)Padding(padding:const EdgeInsets.only(top:10),child:Wrap(spacing:6,runSpacing:4,children:[
              for(final key in ['全部',...colors.keys])ChoiceChip(
                showCheckmark:false,
                selected:phase==key,selectedColor:colors[key]??ink,
                backgroundColor:(colors[key]??ink).withValues(alpha:.09),
                label:Text('$key ${key=='全部'?people.length:people.where((p)=>p['status']==key).length}'),
                labelStyle:TextStyle(color:phase==key?Colors.white:colors[key]??ink,fontWeight:FontWeight.w700),
                onSelected:(_)=>setState(()=>phase=key),
              )
            ])),
            Row(children:[Expanded(child:Text('共 ${visible.length} 人')),FilterChip(label:const Text('只看待送'),selected:pendingOnly,onSelected:(v)=>setState(()=>pendingOnly=v))]),
            if (loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 60),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (error != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text('資料讀取失敗\n$error'),
                ),
              )
            else if (visible.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      '目前沒有送禮名單',
                      style: TextStyle(fontSize: 18),
                    ),
                  ),
                ),
              )
          ])),
          if(!loading && error==null)SliverPadding(padding:const EdgeInsets.fromLTRB(20,0,20,40),
            sliver:SliverList.builder(itemCount:visible.length,itemBuilder:(_,index){
                final person=visible[index];
                final id = person['person_id']?.toString() ?? '';
                final name = person['name']?.toString() ?? '未命名';
                final isDelivered = delivered(id);

                return Card(
                  key:ValueKey(id),
                  margin: const EdgeInsets.only(bottom: 12),
                  child: CheckboxListTile(
                    value: isDelivered,
                    onChanged: (value) {
                      if (value == null) return;
                      toggleDelivered(person, value);
                    },
                    controlAffinity: ListTileControlAffinity.trailing,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 8,
                    ),
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(
                            name,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              decoration: isDelivered
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                        ),
                        statusBadge(person),
                      ],
                    ),
                    subtitle: isDelivered
                        ? const Padding(
                            padding: EdgeInsets.only(top: 6),
                            child: Text('已完成送禮'),
                          )
                        : null,
                  ),
                );
              })),
          ],
        ),
      ),
    );
  }
}
