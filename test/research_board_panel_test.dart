import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:floating_log_app/services/research_board.dart';
import 'package:floating_log_app/widgets/research_board_panel.dart';

BoardTask _task({
  String id = 't1',
  String title = '任务甲',
  String status = 'running',
  String kind = 'value',
}) {
  return BoardTask(
    id: id,
    title: title,
    kind: kind,
    kindLabel: '数值',
    kindColor: const Color(0xFFA78BFA),
    status: status,
    statusLabel: status == 'hit' ? '已触发' : '运行中',
    marked: status == 'hit',
    valueText: '66.5 分',
    condText: '≥ 70 分',
    note: '',
    error: '',
    hitAt: '',
    createdAt: '',
    raw: {'id': id, 'title': title, 'kind': kind, 'status': status},
  );
}

BoardReminder _reminder({
  String title = '提醒甲',
  bool isAuto = false,
}) {
  return BoardReminder(
    title: title,
    note: '',
    when: '2026-12-20',
    dateKey: '2026-12-20',
    granularity: 'day',
    granLabel: '天',
    color: const Color(0xFF60A5FA),
    dt: DateTime(2026, 12, 20),
    status: 'upcoming',
    rel: '3天0小时',
    marked: false,
    error: '',
    isAuto: isAuto,
    autoKind: isAuto ? 'div' : '',
    code: '',
    lineIndex: isAuto ? -1 : 0,
    rawLine: isAuto ? '' : '2026-12-20 | $title',
  );
}

void main() {
  BoardData data({
    List<BoardTask>? tasks,
    List<BoardReminder>? reminders,
  }) =>
      BoardData(
        dirMissing: false,
        loadedAt: DateTime(2026, 12, 16, 12),
        tasks: tasks ?? [_task()],
        reminders: reminders ?? [_reminder()],
        tasksUpdatedAt: '',
        remindersUpdatedAt: '',
        autoAt: '',
        remindersText: '2026-12-20 | 提醒甲',
      );

  Widget host({
    required BoardData d,
    void Function(BoardTask)? onEditTask,
    void Function(BoardReminder)? onEditReminder,
    VoidCallback? onAddTask,
    VoidCallback? onAddReminder,
    void Function(String)? onNoteDroppedOnTasks,
    void Function(String)? onNoteDroppedOnReminders,
    Widget? dropOut,
  }) {
    return MaterialApp(
      home: Scaffold(
        backgroundColor: const Color(0xFF101214),
        body: Row(
          children: [
            Expanded(
              child: ResearchBoardPanel(
                data: d,
                loading: false,
                saving: false,
                collapsed: false,
                onToggleCollapsed: () {},
                onRefresh: () {},
                onAddTask: onAddTask ?? () {},
                onAddReminder: onAddReminder ?? () {},
                onEditTask: onEditTask ?? (_) {},
                onEditReminder: onEditReminder ?? (_) {},
                onNoteDroppedOnTasks: onNoteDroppedOnTasks ?? (_) {},
                onNoteDroppedOnReminders: onNoteDroppedOnReminders ?? (_) {},
                maxBodyHeight: 400,
              ),
            ),
            SizedBox(width: 160, child: dropOut ?? const SizedBox()),
          ],
        ),
      ),
    );
  }

  testWidgets('点任务行 → onEditTask；点手动提醒 → onEditReminder；自动提醒不可编辑', (tester) async {
    BoardTask? editedTask;
    BoardReminder? editedReminder;
    await tester.binding.setSurfaceSize(const Size(900, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(host(
      d: data(reminders: [_reminder(title: '手动提醒'), _reminder(title: '自动提醒', isAuto: true)]),
      onEditTask: (t) => editedTask = t,
      onEditReminder: (r) => editedReminder = r,
    ));
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.text('任务甲'));
    await tester.pump();
    expect(editedTask?.id, 't1');

    await tester.tap(find.text('手动提醒'));
    await tester.pump();
    expect(editedReminder?.title, '手动提醒');

    editedReminder = null;
    await tester.tap(find.text('自动提醒'));
    await tester.pump();
    expect(editedReminder, isNull); // 自动提醒只读
  });

  testWidgets('节标题的 + 号触发新建回调（观察任务 / 定时提醒各一个）', (tester) async {
    var addTask = 0;
    var addRem = 0;
    await tester.binding.setSurfaceSize(const Size(900, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(host(
      d: data(),
      onAddTask: () => addTask++,
      onAddReminder: () => addRem++,
    ));
    await tester.pump(const Duration(milliseconds: 200));

    final plus = find.byIcon(Icons.add);
    expect(plus, findsNWidgets(2));
    await tester.tap(plus.at(0));
    await tester.pump();
    expect(addTask, 1);
    await tester.tap(plus.at(1));
    await tester.pump();
    expect(addRem, 1);
  });

  testWidgets('便签拖到两节上 → 分别触发 onNoteDroppedOnTasks / onNoteDroppedOnReminders', (tester) async {
    String? droppedTask;
    String? droppedRem;
    await tester.binding.setSurfaceSize(const Size(1000, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(host(
      d: data(),
      onNoteDroppedOnTasks: (t) => droppedTask = t,
      onNoteDroppedOnReminders: (t) => droppedRem = t,
      dropOut: Draggable<String>(
        data: '一条便签',
        feedback: const SizedBox(width: 40, height: 20),
        child: const Text('源便签', style: TextStyle(color: Colors.white)),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 200));

    // 拖到「观察任务」节的区域（任务行上）
    final g1 = await tester.startGesture(tester.getCenter(find.text('源便签')));
    await g1.moveTo(tester.getCenter(find.text('任务甲')));
    await tester.pump();
    await g1.up();
    await tester.pump(const Duration(milliseconds: 100));
    expect(droppedTask, '一条便签');

    // 拖到「定时提醒」节（提醒行上）
    final g2 = await tester.startGesture(tester.getCenter(find.text('源便签')));
    await g2.moveTo(tester.getCenter(find.text('提醒甲')));
    await tester.pump();
    await g2.up();
    await tester.pump(const Duration(milliseconds: 100));
    expect(droppedRem, '一条便签');
  });

  testWidgets('看板行可拖出为 BoardDragPayload（供便签区接收）', (tester) async {
    BoardDragPayload? got;
    await tester.binding.setSurfaceSize(const Size(1000, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(host(
      d: data(),
      dropOut: DragTarget<BoardDragPayload>(
        onWillAcceptWithDetails: (_) => true,
        onAcceptWithDetails: (d) => got = d.data,
        builder: (ctx, cand, rej) => Container(
          alignment: Alignment.center,
          color: cand.isNotEmpty ? Colors.green : Colors.grey,
          child: const Text('DROP'),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 200));

    final g = await tester.startGesture(tester.getCenter(find.text('任务甲')));
    await g.moveTo(tester.getCenter(find.text('DROP')));
    await tester.pump();
    await g.up();
    await tester.pump(const Duration(milliseconds: 100));
    expect(got, isNotNull);
    expect(got!.kind, 'task');
    expect(got!.title, '任务甲');
  });
}
