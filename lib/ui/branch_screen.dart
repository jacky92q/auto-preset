import 'package:material_ui/material_ui.dart';

import 'widgets/rule_lists.dart';

/// 분기 하나를 편집합니다. 저장하면 {conditions, actions} 를 돌려줍니다.
class BranchScreen extends StatefulWidget {
  const BranchScreen({super.key, this.branch});

  final Map<String, dynamic>? branch;

  @override
  State<BranchScreen> createState() => _BranchScreenState();
}

class _BranchScreenState extends State<BranchScreen> {
  late Map<String, dynamic> _conditions = Map<String, dynamic>.from(
    widget.branch?['conditions'] as Map? ?? {},
  );
  late Map<String, dynamic> _actions = Map<String, dynamic>.from(
    widget.branch?['actions'] as Map? ?? {},
  );

  @override
  Widget build(BuildContext context) {
    final title = Theme.of(context).textTheme.titleMedium;
    return Scaffold(
      appBar: AppBar(title: const Text('조건 분기')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('이 조건이면', style: title),
          ConditionList(
            conditions: _conditions,
            onChanged: (v) => setState(() => _conditions = v),
          ),
          const SizedBox(height: 24),
          Text('이렇게 바꿔요 (기본 설정에 덮어씀)', style: title),
          ActionList(
            actions: _actions,
            onChanged: (v) => setState(() => _actions = v),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: _conditions.isEmpty || _actions.isEmpty
                ? null
                : () => Navigator.pop(context, <String, dynamic>{
                    'conditions': _conditions,
                    'actions': _actions,
                  }),
            child: const Text('분기 저장'),
          ),
        ),
      ),
    );
  }
}
