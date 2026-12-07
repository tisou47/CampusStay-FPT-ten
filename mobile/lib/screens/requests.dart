import 'dart:io';

// ignore: deprecated_member_use (MOB-26: material_ui would be a new dependency; the app still builds with 3.47)
import 'package:flutter/material.dart';

import '../api.dart';
import '../common.dart';
import '../files.dart';
import 'handover.dart' show conditionName;
import 'payments.dart';

/// A request on an item names it in the language in use; a Missing one says so instead of its category (web MyRequests).
String _reqTitle(Json r) {
  final target = r.obj('target');
  if (target == null) return r.text('title');
  return (isVietnamese() ? target.str('labelVi') : null) ?? target.text('label');
}

String _reqKind(Json r) => r.str('kind') == 'MISSING' ? conditionName('MISSING') : label(r.str('category'));

/// Requests (web SCR-MNT-01, phone Activity › Requests): Maintenance and Room changes (next-Term requests: room
/// change, swap, extension, end of stay) with what each needs from the student — confirm a fix, pay, answer a
/// swap. `GET /students/me/requests?kind=maintenance|room-changes`.
class RequestsList extends StatefulWidget {
  const RequestsList({super.key, this.initial = 'maintenance'});

  final String initial;

  @override
  State<RequestsList> createState() => _RequestsListState();
}

class _RequestsListState extends State<RequestsList> {
  late String _kind = widget.initial;
  Key _key = UniqueKey();

  Future<void> _open(Widget page) async {
    await push(context, page);
    if (mounted) setState(() => _key = UniqueKey());
  }

  /// Before the request deadline (M3) the student cancels their room change or the swap invitation they sent; it still
  /// counts as their one request of the Term.
  Future<void> _cancel(Json r) async {
    final ok = await confirm(
      context,
      title: '${t('Cancel', 'Huỷ')} ${r.text('id')}?',
      body: t(
        'It still counts as your one request of this Term: you cannot send another one.',
        'Yêu cầu này vẫn được tính là yêu cầu duy nhất của bạn trong kỳ: bạn không thể gửi yêu cầu khác.',
      ),
      yes: t('Cancel request', 'Huỷ yêu cầu'),
      no: t('Keep it', 'Giữ lại'),
      danger: true,
    );
    if (!ok) return;
    final swap = r.str('typeLabel') == 'Swap';
    try {
      await Api.post('/${swap ? 'swaps' : 'room-changes'}/${r.text('id')}/cancel', {});
      toast(t('Request cancelled', 'Đã huỷ yêu cầu'));
    } on ApiException catch (e) {
      toast(e.message);
    }
    if (mounted) setState(() => _key = UniqueKey());
  }

  Future<void> _new() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (key, icon, text) in [
              ('maintenance', Icons.build_outlined, t('Report a problem', 'Báo hỏng')),
              ('room-change', Icons.swap_horiz, t('Change Room next Term', 'Đổi phòng kỳ sau')),
              ('swap', Icons.people_outline, t('Swap Beds for next Term', 'Đổi chỗ kỳ sau')),
            ])
              ListTile(leading: Icon(icon), title: Text(text), onTap: () => Navigator.pop(context, key)),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    await _open(switch (choice) {
      'maintenance' => const NewMaintenanceScreen(),
      'room-change' => const NewRoomChangeScreen(),
      _ => const SwapScreen(),
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: Loader<Json>(
            key: ValueKey('$_kind$_key'),
            fetch: () => Api.get('/students/me/requests?kind=$_kind&pageSize=50'),
            builder: (context, d, reload) {
              final items = d.objects('items');
              final counts = d.obj('counts');
              final resolved = _kind == 'maintenance' ? items.where(_canConfirm).firstOrNull : null;
              return Cards(
                bottom: 96,
                children: [
                  Filters(
                    value: _kind,
                    onChanged: (v) => setState(() => _kind = v),
                    items: [
                      (
                        'maintenance',
                        '${t('Maintenance', 'Sửa chữa')}${counts?.number('maintenance') != null ? ' (${counts!.number('maintenance')})' : ''}',
                      ),
                      (
                        'room-changes',
                        '${t('Room changes', 'Đổi phòng')}${counts?.number('roomChanges') != null ? ' (${counts!.number('roomChanges')})' : ''}',
                      ),
                    ],
                  ),
                  if (resolved != null) _ConfirmFix(request: resolved, done: reload),
                  if (items.isEmpty)
                    _kind == 'maintenance'
                        ? EmptyState(
                            icon: Icons.build_outlined,
                            title: t('No maintenance requests', 'Chưa có yêu cầu sửa chữa'),
                            body: t(
                              'Report a problem in your Room and the maintenance staff will fix it.',
                              'Báo sự cố trong phòng để nhân viên kỹ thuật sửa.',
                            ),
                          )
                        : EmptyState(
                            icon: Icons.swap_horiz,
                            title: t('No room changes yet', 'Chưa có yêu cầu đổi phòng'),
                            body: t(
                              'Ask the dormitory office to move you to another Room, or agree a swap with another Student.',
                              'Đề nghị văn phòng KTX chuyển bạn sang phòng khác, hoặc thoả thuận đổi chỗ với sinh viên khác.',
                            ),
                          )
                  else
                    StatusList(
                      children: [
                        for (final r in items)
                          if (_kind == 'maintenance')
                            StatusRow(
                              icon: Icons.build_outlined,
                              title: _reqTitle(r),
                              note: r.str('visitWindow') != null
                                  ? t('Visit ', 'Lịch đến ') + r.text('visitWindow')
                                  : joinDot([label(r.str('location')), day(r.str('reportedAt'))]),
                              trailing: StatusChip(r.str('status')),
                              onTap: () => _open(MaintenanceScreen(id: r.text('id'))),
                            )
                          else
                            StatusRow(
                              icon: Icons.swap_horiz,
                              title: label(r.str('typeLabel')),
                              note: joinDot([
                                label(r.str('summary')),
                                if (r.obj('decision')?.str('note') != null) label(r.obj('decision')!.str('note')),
                              ]),
                              trailing: StatusChip(r.str('status')),
                              below: [
                                if (r.str('invoiceId') != null)
                                  _SmallButton(
                                    t('Pay', 'Thanh toán'),
                                    () => _open(InvoiceScreen(id: r.text('invoiceId'))),
                                  ),
                                if (r.str('invitationId') != null)
                                  _SmallButton(
                                    t('Answer', 'Trả lời'),
                                    () => _open(SwapInvitationScreen(id: r.text('invitationId'))),
                                  ),
                                if (r.flag('canChange') && r.str('typeLabel') != 'Swap')
                                  _SmallButton(t('Change', 'Sửa'), () => _open(const NewRoomChangeScreen())),
                                if (r.flag('canChange'))
                                  _SmallButton(t('Cancel', 'Huỷ'), () => _cancel(r), outlined: true),
                              ],
                            ),
                      ],
                    ),
                ],
              );
            },
          ),
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: CreateButton(label: t('New request', 'Yêu cầu mới'), onPressed: _new),
        ),
      ],
    );
  }
}

/// A request waits for this student's confirmation (`toConfirm`): the fix is done and they confirm it; one the
/// dormitory office opened in their Room (`reportedByYou: false`) is followed the same way.
bool _canConfirm(Json r) => r.flag('toConfirm');

Widget _maintenanceStatus(Json r) => _canConfirm(r)
    ? Tag(t('Awaiting confirmation · confirm the fix', 'Chờ xác nhận · hãy xác nhận đã sửa'), tone: Tone.success)
    : StatusChip(r.str('status'));

/// Runs one answer at a time: [builder] gets whether one is running and the way to start one (MOB-25).
class _OneAtATime extends StatefulWidget {
  const _OneAtATime({required this.builder});

  final Widget Function(bool busy, Future<void> Function(Future<void> Function() action) run) builder;

  @override
  State<_OneAtATime> createState() => _OneAtATimeState();
}

class _OneAtATimeState extends State<_OneAtATime> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(_busy, _run);
}

class _SmallButton extends StatelessWidget {
  const _SmallButton(this.text, this.onPressed, {this.outlined = false});

  final String text;
  final VoidCallback? onPressed;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, 32)),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
      visualDensity: VisualDensity.compact,
    );
    return outlined
        ? OutlinedButton(style: style, onPressed: onPressed, child: Text(text))
        : FilledButton(style: style, onPressed: onPressed, child: Text(text));
  }
}

/// "Is it fixed?" for the first request waiting for the student's confirmation (spec 2026-12-07 §3): confirming
/// completes it; if it is not fixed the student reports it again. `POST /maintenance-requests/{id}/confirm`.
class _ConfirmFix extends StatefulWidget {
  const _ConfirmFix({required this.request, required this.done});

  final Json request;
  final Future<void> Function() done;

  @override
  State<_ConfirmFix> createState() => _ConfirmFixState();
}

class _ConfirmFixState extends State<_ConfirmFix> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    return Panel(
      color: Tone.success.bg,
      border: Tone.success.mark.withValues(alpha: 0.35),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Row(
            spacing: 8,
            children: [
              Icon(Icons.task_alt, size: 20, color: Tone.success.mark),
              Expanded(
                child: Text(
                  t('Is “${_reqTitle(r)}” fixed?', '“${_reqTitle(r)}” đã sửa xong chưa?'),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          BusyButton(label: t('Confirm the fix', 'Xác nhận đã sửa'), busy: _busy, onPressed: _confirm),
        ],
      ),
    );
  }

  Future<void> _confirm() async {
    setState(() => _busy = true);
    if (await confirmMaintenance(widget.request.text('id'))) await widget.done();
    if (mounted) setState(() => _busy = false);
  }
}

/// Confirms the fix of a request waiting for the student; true when it worked.
Future<bool> confirmMaintenance(String id) async {
  final ok = await attempt(
    () => Api.post('/maintenance-requests/${Uri.encodeComponent(id)}/confirm'),
    success: t('Thanks for confirming. $id is now completed.', 'Cảm ơn bạn. $id đã hoàn tất.'),
  );
  return ok != null;
}

/// A maintenance request (web Request drawer): status, details, progress, the office's updates; Confirm when the fix
/// waits for the student, Cancel (with a reason) while nobody has started on a request of theirs.
/// `GET /maintenance-requests/{id}`, `POST …/confirm`, `POST …/cancel { reason }`.
class MaintenanceScreen extends StatelessWidget {
  const MaintenanceScreen({super.key, required this.id});

  final String id;

  Future<bool> _cancel(BuildContext context) async {
    final reason = TextEditingController();
    final ok = await confirm(
      context,
      title: t('Cancel $id?', 'Huỷ $id?'),
      body: t(
        'Nobody has started on it. The request is cancelled and nobody comes.',
        'Chưa ai bắt đầu xử lý. Yêu cầu bị huỷ và sẽ không có ai đến.',
      ),
      content: TextField(
        controller: reason,
        maxLength: 500,
        decoration: InputDecoration(labelText: t('Why do you cancel it?', 'Vì sao bạn huỷ?')),
      ),
      yes: t('Cancel request', 'Huỷ yêu cầu'),
      no: t('Keep it', 'Giữ lại'),
      danger: true,
    );
    // not disposed: the dialog still reads it while it closes
    final why = reason.text.trim();
    if (!ok) return false;
    if (why.isEmpty) {
      toast(t('Say why you cancel it.', 'Hãy cho biết lý do huỷ.'), error: true);
      return false;
    }
    final path = '/maintenance-requests/${Uri.encodeComponent(id)}/cancel';
    return await attempt(() => Api.post(path, {'reason': why}), success: t('Request cancelled', 'Đã huỷ yêu cầu')) !=
        null;
  }

  @override
  Widget build(BuildContext context) {
    return SubPage(
      title: id,
      body: Loader<Json>(
        fetch: () => Api.get('/maintenance-requests/${Uri.encodeComponent(id)}'),
        builder: (context, r, reload) {
          final status = r.str('status');
          final mine = r['reportedByYou'] != false;
          final cancelled = status == 'Cancelled';
          final completed = status == 'Completed';
          final fixed = completed || status == 'Awaiting confirmation';
          final updates = r.objects('events').where((e) => e.str('message') != null).toList();
          return Cards(
            children: [
              Section(
                title: _reqTitle(r),
                subtitle: joinDot([r.str('id'), _reqKind(r), label(r.str('location'))]),
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _maintenanceStatus(r),
                      Text(
                        t('Reported ', 'Báo lúc ') + moment(r.str('reportedAt')),
                        style: const TextStyle(fontSize: 13, color: Tokens.fgTertiary),
                      ),
                    ],
                  ),
                  if (!mine)
                    Note(
                      t(
                        'The dormitory office opened this request in your Room. Maintenance staff will come in to fix it.',
                        'Văn phòng KTX đã mở yêu cầu này trong phòng của bạn. Nhân viên kỹ thuật sẽ vào phòng để sửa.',
                      ),
                    ),
                  Line(t('Room', 'Phòng'), r.str('room') ?? '—'),
                  if (r.str('assignee') != null) Line(t('Being fixed by', 'Người xử lý'), r.text('assignee')),
                  if (r.str('visitWindow') != null) Line(t('Visit window', 'Lịch đến'), r.text('visitWindow')),
                  Text(r.str('description') ?? '—', style: const TextStyle(color: Tokens.fgSecondary)),
                ],
              ),
              Section(
                title: t('Progress', 'Tiến trình'),
                children: [
                  Timeline(
                    items: [
                      (
                        mine ? t('Created', 'Đã tạo') : t('Opened by the dormitory office', 'Do văn phòng KTX mở'),
                        moment(r.str('reportedAt')),
                        'done',
                      ),
                      if (cancelled)
                        (t('Cancelled', 'Đã huỷ'), label(r.str('cancelReason')), 'done')
                      else ...[
                        (
                          r.str('assignee') != null
                              ? t('Being fixed by ${r.text('assignee')}', '${r.text('assignee')} đang sửa')
                              : t('Fixed by maintenance staff', 'Nhân viên kỹ thuật sửa'),
                          r.str('visitWindow') != null
                              ? t('Visit ', 'Lịch đến ') + r.text('visitWindow')
                              : status == 'Created'
                              ? t('Usually within 24 hours', 'Thường trong 24 giờ')
                              : null,
                          fixed ? 'done' : 'current',
                        ),
                        (
                          t('Confirmed', 'Đã xác nhận'),
                          completed ? t('Completed', 'Hoàn tất') : null,
                          completed
                              ? 'done'
                              : fixed
                              ? 'current'
                              : 'upcoming',
                        ),
                      ],
                    ],
                  ),
                ],
              ),
              if (updates.isNotEmpty)
                Section(
                  title: t('Updates from the dormitory office', 'Cập nhật từ văn phòng KTX'),
                  children: [
                    for (final e in updates)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          Text(label(e.text('message'))),
                          Text(
                            joinDot([e.str('who'), moment(e.str('at'))]),
                            style: const TextStyle(fontSize: 13, color: Tokens.fgTertiary),
                          ),
                        ],
                      ),
                  ],
                ),
              if (_canConfirm(r))
                _OneAtATime(
                  builder: (busy, run) => BusyButton(
                    label: t('Confirm the fix', 'Xác nhận đã sửa'),
                    busy: busy,
                    onPressed: () => run(() async {
                      if (await confirmMaintenance(id)) await reload();
                    }),
                  ),
                ),
              // The dialog asks first, so no busy state: a second tap cannot reach the button behind it.
              if (mine && status == 'Created')
                BusyButton(
                  label: t('Cancel request', 'Huỷ yêu cầu'),
                  outlined: true,
                  onPressed: () async {
                    if (await _cancel(context)) await reload();
                  },
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Reporting a problem in the student's Room (web SCR-MNT-02, spec 2026-12-07 §3): one thing of the Room or the Bed (a
/// furniture item or a room fixture), whether an item needs repair or is missing, a description, urgency, whether
/// Staff may enter, up to five photos. A thing with an open request cannot be reported again. Pops `true` when sent.
/// `GET /maintenance-requests/options?for=student` → `{ things: [{ kind, id, label, labelVi, condition, openRequest }] }`,
/// `POST /maintenance-requests` (multipart) `targetKind, targetId, kind, description, urgency, staffMayEnter, photos`.
class NewMaintenanceScreen extends StatelessWidget {
  const NewMaintenanceScreen({super.key});

  /// The form's options with the furniture items the student may name: the Room's shared items and their own Bed's.
  /// A personal item's code ends with the Room and its Bed (BED-A505A is Bed A of A-505), so the roommates' beds,
  /// wardrobes and desks are left out.
  static Future<Json> _fetch() async {
    final results = await Future.wait<Json?>([
      Api.get('/maintenance-requests/options?for=student'),
      Api.get('/students/me/allocation').then<Json?>((v) => v, onError: (_) => null),
    ]);
    final options = results[0]!;
    final home = results[1]?.obj('allocation');
    final room = home?.str('room');
    final bed = home?.str('bed');
    if (room == null || bed == null) return options;
    final personal = RegExp('-${RegExp.escape(room.replaceAll('-', ''))}([A-Z])\$');
    final furniture = options.objects('furniture').where((f) {
      final match = personal.firstMatch(f.text('assetCode'));
      return match == null || match.group(1) == bed;
    }).toList();
    return {...options, 'furniture': furniture};
  }

  @override
  Widget build(BuildContext context) {
    return SubPage(
      title: t('Report a problem', 'Báo hỏng'),
      body: Loader<Json>(
        fetch: _fetch,
        builder: (context, options, reload) => _MaintenanceForm(options: options),
      ),
    );
  }
}

class _MaintenanceForm extends StatefulWidget {
  const _MaintenanceForm({required this.options});

  final Json options;

  @override
  State<_MaintenanceForm> createState() => _MaintenanceFormState();
}

class _MaintenanceFormState extends State<_MaintenanceForm> {
  static const _maxPhotos = 5;
  final _description = TextEditingController();
  Json? _thing;
  bool _missing = false;
  bool _urgent = false;
  bool _entry = true;
  final List<Picked> _photos = [];
  Map<String, String> _errors = const {};
  String? _message;
  bool _busy = false;
  bool _touched = false;

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  String _name(Json x) => (isVietnamese() ? x.str('labelVi') : null) ?? x.text('label');

  Future<void> _send() async {
    setState(() => _touched = true);
    final thing = _thing;
    if (thing == null || _description.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      final result = await Api.multipart(
        '/maintenance-requests',
        {
          'targetKind': thing.text('kind'),
          'targetId': thing.text('id'),
          'kind': _missing && thing.str('kind') == 'ITEM' ? 'MISSING' : 'REPAIR',
          'description': _description.text.trim(),
          'urgency': _urgent ? 'Urgent' : 'Normal',
          'staffMayEnter': '$_entry',
        },
        [for (final p in _photos) ('photos', p.path)],
      );
      toast(
        t(
          '${result.str('id') ?? 'Your request'} was sent to the maintenance staff.',
          '${result.str('id') ?? 'Yêu cầu'} đã được gửi tới nhân viên kỹ thuật.',
        ),
      );
      if (mounted) Navigator.pop(context, true);
      return;
    } on ApiException catch (e) {
      _errors = e.fields;
      _message = e.message;
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _thingTile(Json x) {
    final open = x.str('openRequest');
    final selected = identical(_thing, x);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      enabled: open == null,
      leading: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_off,
        color: selected ? Tokens.primary : Tokens.fgTertiary,
      ),
      title: Text(_name(x)),
      subtitle: Text(open != null ? t('$open is open', '$open đang mở') : conditionName(x.str('condition'))),
      onTap: () => setState(() {
        _thing = x;
        if (x.str('kind') != 'ITEM') _missing = false;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final things = widget.options.objects('things');
    final items = things.where((x) => x.str('kind') == 'ITEM').toList();
    final fixtures = things.where((x) => x.str('kind') == 'FIXTURE').toList();
    final form = ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Column(
          spacing: 14,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t('What needs repair?', 'Món nào cần sửa?'), style: const TextStyle(fontWeight: FontWeight.w600)),
            Text(
              t(
                'A request names one thing. Something with an open request cannot be reported again.',
                'Mỗi yêu cầu chỉ nói về một món. Món đang có yêu cầu mở thì không báo lại được.',
              ),
              style: const TextStyle(fontSize: 13, color: Tokens.fgSecondary),
            ),
            if (things.isEmpty) Note(t('You have no Room to report on.', 'Bạn chưa có phòng để báo hỏng.')),
            if (items.isNotEmpty) ...[
              Text(t('Furniture', 'Nội thất'), style: const TextStyle(fontWeight: FontWeight.w500)),
              Column(children: [for (final x in items) _thingTile(x)]),
            ],
            if (fixtures.isNotEmpty) ...[
              Text(
                t('Room fixtures', 'Thiết bị cố định của phòng'),
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
              Column(children: [for (final x in fixtures) _thingTile(x)]),
            ],
            if (_touched && _thing == null) Note(t('Choose what needs repair.', 'Hãy chọn món cần sửa.'), error: true),
            if (_errors['targetId'] != null) Note(_errors['targetId']!, error: true),
            if (_thing?.str('kind') == 'ITEM')
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(conditionName('NEEDS_REPAIR')),
                    selected: !_missing,
                    onSelected: (_) => setState(() => _missing = false),
                  ),
                  ChoiceChip(
                    label: Text(conditionName('MISSING')),
                    selected: _missing,
                    onSelected: (_) => setState(() => _missing = true),
                  ),
                ],
              ),
            Input(
              controller: _description,
              label: t('What is wrong?', 'Có vấn đề gì?'),
              lines: 3,
              maxLength: 2000,
              error:
                  _errors['description'] ??
                  (_touched && _description.text.trim().isEmpty
                      ? t('Describe the problem.', 'Hãy mô tả sự cố.')
                      : null),
            ),
            Text(t('Urgency', 'Mức độ'), style: const TextStyle(fontWeight: FontWeight.w500)),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: Text(label('Normal')),
                  selected: !_urgent,
                  onSelected: (_) => setState(() => _urgent = false),
                ),
                ChoiceChip(
                  label: Text(label('Urgent')),
                  selected: _urgent,
                  onSelected: (_) => setState(() => _urgent = true),
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t('Staff may enter when I am not in', 'Nhân viên được vào phòng khi tôi vắng mặt')),
              value: _entry,
              onChanged: (v) => setState(() => _entry = v),
            ),
            Text(
              t('Photos (up to $_maxPhotos)', 'Ảnh (tối đa $_maxPhotos)'),
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in _photos)
                  Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.file(
                          File(p.path),
                          width: 88,
                          height: 88,
                          fit: BoxFit.cover,
                          semanticLabel: p.name,
                        ),
                      ),
                      Positioned(
                        right: 0,
                        top: 0,
                        child: IconButton.filledTonal(
                          visualDensity: VisualDensity.compact,
                          tooltip: t('Remove ${p.name}', 'Bỏ ${p.name}'),
                          onPressed: () => setState(() => _photos.remove(p)),
                          icon: const Icon(Icons.close, size: 16),
                        ),
                      ),
                    ],
                  ),
                if (_photos.length < _maxPhotos)
                  SizedBox(
                    width: 88,
                    height: 88,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
                      onPressed: () async {
                        final picked = await pickImages(_maxPhotos - _photos.length);
                        if (mounted) setState(() => _photos.addAll(picked));
                      },
                      child: Icon(Icons.add_a_photo_outlined, semanticLabel: t('Add photos', 'Thêm ảnh')),
                    ),
                  ),
              ],
            ),
            if (_message != null) Note(_message!, error: true),
            BusyButton(label: t('Submit request', 'Gửi yêu cầu'), busy: _busy, onPressed: _send),
            Note(
              t(
                'Next: Created → Being fixed → You confirm the fix.',
                'Tiếp theo: Đã tạo → Đang sửa → Bạn xác nhận đã sửa.',
              ),
            ),
          ],
        ),
      ],
    );
    return LeaveGuard(
      dirty: () => _thing != null || _description.text.trim().isNotEmpty || _photos.isNotEmpty,
      child: form,
    );
  }
}

/// Requesting a room change for the next Term (web SCR-REQ-02, spec §6.10): same kind elsewhere, another Room Class or
/// another Room Type, a reason, and the next-Term price of the new Bed. `GET /room-changes/options`, `POST /room-changes`.
class NewRoomChangeScreen extends StatelessWidget {
  const NewRoomChangeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SubPage(
      title: t('Room change next Term', 'Đổi phòng kỳ sau'),
      body: Loader<Json>(
        fetch: () => Api.get('/room-changes/options'),
        builder: (context, opts, reload) => opts.obj('currentRoom') == null
            ? Cards(
                children: [
                  Alert(
                    tone: Tone.info,
                    title: t('Room changes open with the requests window', 'Đổi phòng mở cùng đợt nhận yêu cầu'),
                    body: label(opts.str('unavailable')),
                  ),
                ],
              )
            : _RoomChangeForm(opts: opts),
      ),
    );
  }
}

class _RoomChangeForm extends StatefulWidget {
  const _RoomChangeForm({required this.opts});

  final Json opts;

  @override
  State<_RoomChangeForm> createState() => _RoomChangeFormState();
}

class _RoomChangeFormState extends State<_RoomChangeForm> {
  String _kind = 'same';
  String? _newType;
  String? _reason;
  final _details = TextEditingController();
  bool _understood = false;
  bool _busy = false;
  String? _error;

  Json get _cur => widget.opts.obj('currentRoom')!;

  /// The student's Submitted request while they can still change it (before M3), else null.
  Json? get _mine => widget.opts.obj('myRequest');

  @override
  void initState() {
    super.initState();
    final mine = _mine;
    _kind = mine?.str('kind') == 'type' ? 'type' : 'same';
    _newType = mine?.str('kind') == 'type'
        ? mine!.str('roomTypeId')
        : widget.opts.objects('roomTypes').where((r) => r.str('id') != _cur.str('roomTypeId')).firstOrNull?.str('id') ??
              _cur.str('roomTypeId');
    _reason = mine?.str('reason');
    _details.text = mine?.str('details') ?? '';
  }

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  num? _price(String? type, String? cls) => widget.opts
      .objects('prices')
      .where((p) => p.str('roomTypeId') == type && p.str('roomClassId') == cls)
      .firstOrNull
      ?.number('termPrice');

  String _name(String list, String? id) =>
      label(widget.opts.objects(list).where((x) => x.str('id') == id).firstOrNull?.str('name'));

  @override
  Widget build(BuildContext context) {
    final opts = widget.opts;
    final cur = _cur;
    final window = opts.obj('window');
    final targetType = _kind == 'type' ? _newType : cur.str('roomTypeId');
    // A room change keeps the Room Class: only Managers set a Room's class per Term.
    final targetClass = cur.str('roomClassId');
    final form = Cards(
      children: [
        if (_error != null)
          Alert(tone: Tone.error, title: t('Could not submit the request', 'Không gửi được yêu cầu'), body: _error),
        if (_mine != null)
          Alert(
            tone: Tone.info,
            title: t('You are changing ', 'Bạn đang sửa ') + _mine!.text('id'),
            body: t(
              'You can change or cancel your request until ${moment(window?.str('closesAt'))}. Staff decide after that.',
              'Bạn có thể sửa hoặc huỷ yêu cầu tới ${moment(window?.str('closesAt'))}. Sau đó nhân viên xét duyệt.',
            ),
          ),
        if (!opts.flag('canAsk') && _mine == null)
          Alert(
            tone: Tone.warning,
            title: t('You cannot ask now', 'Hiện chưa thể gửi yêu cầu'),
            body: label(opts.str('unavailable')),
          ),
        Section(
          title: t('Your Bed next Term', 'Giường của bạn kỳ sau'),
          children: [
            Text(
              '${roomBed(cur.str('room'), cur.str('bed'))} · ${label(cur.str('roomTypeName'))} · ${label(cur.str('roomClassName'))}',
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ],
        ),
        Section(
          title: t('What do you want next Term?', 'Kỳ sau bạn muốn gì?'),
          children: [
            for (final (value, text) in [
              ('same', t('Same Room Type, different Room', 'Cùng loại phòng, phòng khác')),
              ('type', t('Different Room Type', 'Loại phòng khác')),
            ])
              OptionTile(selected: _kind == value, title: text, onTap: () => setState(() => _kind = value)),
            Choice<String>(
              name: _kind == 'type' ? t('New Room Type', 'Loại phòng mới') : t('Room Type', 'Loại phòng'),
              values: [
                for (final r in opts.objects('roomTypes'))
                  if (_kind != 'type' || r.str('id') != cur.str('roomTypeId')) r.text('id'),
              ],
              text: (id) => _name('roomTypes', id),
              value: targetType,
              enabled: _kind == 'type',
              onChanged: (v) => setState(() => _newType = v),
            ),
            Choice<String>(
              name: t('Room Class', 'Hạng phòng'),
              values: [for (final c in opts.objects('roomClasses')) c.text('id')],
              text: (id) => _name('roomClasses', id),
              value: targetClass,
              enabled: false,
              onChanged: (_) {},
            ),
            Choice<String>(
              name: t('Reason', 'Lý do'),
              values: opts.strings('reasons'),
              text: label,
              value: _reason,
              onChanged: (v) => setState(() => _reason = v),
            ),
            Input(controller: _details, label: t('Details (optional)', 'Chi tiết (không bắt buộc)'), lines: 2),
            Check(
              value: _understood,
              label: t(
                "I understand the change takes effect next Term: I keep my Room until then and pay the next Term's price of the new Bed.",
                'Tôi hiểu thay đổi có hiệu lực từ kỳ sau: tôi giữ phòng hiện tại tới lúc đó và trả giá kỳ sau của giường mới.',
              ),
              onChanged: (v) => setState(() => _understood = v),
            ),
          ],
        ),
        Section(
          title: t('Next-Term fee', 'Phí kỳ sau'),
          children: [
            Line(
              t(
                'Your Bed now · ${label(cur.str('roomClassName'))}',
                'Giường hiện tại · ${label(cur.str('roomClassName'))}',
              ),
              money(_price(cur.str('roomTypeId'), cur.str('roomClassId'))),
            ),
            Line(
              t('New · ', 'Mới · ') +
                  (_kind == 'type'
                      ? '${_name('roomTypes', targetType)} ${_name('roomClasses', targetClass)}'
                      : _name('roomClasses', targetClass)),
              money(_price(targetType, targetClass)),
              strong: true,
            ),
            Note(
              t(
                'The price per Bed in ${window?.str('termName') ?? 'the next Term'}. Nothing is charged or refunded now: the next-Term fee is issued for the Bed you hold next Term.',
                'Giá mỗi giường của ${window?.str('termName') ?? 'kỳ sau'}. Không thu hay hoàn tiền lúc này: phí kỳ sau được phát hành theo giường bạn giữ kỳ sau.',
              ),
            ),
          ],
        ),
        Alert(
          tone: Tone.info,
          title: t('How room changes work', 'Cách đổi phòng'),
          body: t(
            'One request per Term, which you can change or cancel until ${moment(window?.str('closesAt'))}. Staff decide after that, by ${moment(window?.str('decisionsDueAt'))}, and pick a free Bed; you move at the start of the next Term.',
            'Mỗi kỳ một yêu cầu, bạn có thể sửa hoặc huỷ tới ${moment(window?.str('closesAt'))}. Sau đó nhân viên quyết định trước ${moment(window?.str('decisionsDueAt'))} và chọn giường trống; bạn chuyển khi kỳ sau bắt đầu.',
          ),
        ),
        BusyButton(
          label: _mine != null ? t('Save changes', 'Lưu thay đổi') : t('Submit request', 'Gửi yêu cầu'),
          busy: _busy,
          onPressed: !_understood || _reason == null || !(opts.flag('canAsk') || _mine != null)
              ? null
              : () async {
                  setState(() {
                    _busy = true;
                    _error = null;
                  });
                  try {
                    final body = {
                      'termId': window?.str('termId'),
                      'kind': _kind,
                      'roomTypeId': targetType,
                      'roomClassId': targetClass,
                      'reason': _reason,
                      if (_details.text.trim().isNotEmpty) 'details': _details.text.trim(),
                    };
                    final mine = _mine;
                    if (mine != null) {
                      await Api.put('/room-changes/${mine.text('id')}', body);
                      toast(t('${mine.text('id')} is saved.', 'Đã lưu ${mine.text('id')}.'));
                    } else {
                      final r = await Api.post('/room-changes', body);
                      toast(
                        t(
                          '${r.str('id') ?? 'Your request'} submitted: it is approved only if a Bed is free.',
                          'Đã gửi ${r.str('id') ?? 'yêu cầu'}: chỉ được duyệt khi còn giường trống.',
                        ),
                      );
                    }
                    if (context.mounted) Navigator.pop(context, true);
                  } on ApiException catch (e) {
                    setState(() {
                      _error = e.message;
                      _busy = false;
                    });
                  }
                },
        ),
      ],
    );
    return LeaveGuard(dirty: () => _mine == null && (_reason != null || _details.text.trim().isNotEmpty), child: form);
  }
}

/// Swapping next-Term Beds with a specific Student by their code (web SCR-REQ-03, spec §6.10). `POST /swaps`.
class SwapScreen extends StatelessWidget {
  const SwapScreen({super.key});

  @override
  Widget build(BuildContext context) => SubPage(title: t('Swap your Room', 'Đổi chỗ ở'), body: const _SwapSpecific());
}

/// The Bed the student holds for the next Term (swaps are of next-Term Beds).
class _YourBedNextTerm extends StatelessWidget {
  const _YourBedNextTerm();

  @override
  Widget build(BuildContext context) {
    return Loader<Json>(
      fetch: () => Api.get('/students/me/allocation'),
      builder: (context, d, reload) {
        final n = d.obj('nextTerm');
        return Section(
          title: t('Your Bed next Term', 'Giường của bạn kỳ sau'),
          children: [
            if (n?.str('room') == null)
              Text(
                t(
                  'Swaps open with the requests window, when your Bed is kept for the next Term.',
                  'Đổi chỗ mở cùng đợt nhận yêu cầu, khi giường của bạn được giữ cho kỳ sau.',
                ),
                style: const TextStyle(color: Tokens.fgSecondary),
              )
            else ...[
              Line(t('Term', 'Kỳ'), n!.obj('term')?.str('name') ?? '—'),
              Line(t('Room and Bed', 'Phòng và giường'), roomBed(n.str('room'), n.str('bed'))),
              Line(
                t('Type / Class', 'Loại / Hạng'),
                '${label(n.str('roomTypeName'))} · ${label(n.str('roomClassName'))}',
              ),
            ],
            Note(
              t(
                'A swap takes effect at the start of the next Term. Same-Block swaps are approved by Staff; cross-Block swaps by a Manager.',
                'Đổi chỗ có hiệu lực khi kỳ sau bắt đầu. Đổi trong cùng tòa do nhân viên duyệt; khác tòa do Quản lý duyệt.',
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SwapSpecific extends StatefulWidget {
  const _SwapSpecific();

  @override
  State<_SwapSpecific> createState() => _SwapSpecificState();
}

class _SwapSpecificState extends State<_SwapSpecific> {
  final _code = TextEditingController();
  final _reason = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Cards(
      children: [
        if (_error != null)
          Alert(
            tone: Tone.error,
            title: t('This swap cannot be requested', 'Không thể yêu cầu đổi chỗ này'),
            body: _error,
          ),
        Section(
          title: t('Swap with a specific Student', 'Đổi với một sinh viên cụ thể'),
          subtitle: t('Enter their Student code; they approve', 'Nhập mã sinh viên; họ sẽ duyệt'),
          children: [
            Input(
              controller: _code,
              label: t('Student code of the person you swap with', 'Mã sinh viên của người đổi với bạn'),
              helper: t(
                'For privacy we never show who the code belongs to.',
                'Vì quyền riêng tư, hệ thống không cho biết mã thuộc về ai.',
              ),
              hint: 'SE190702',
              capitalize: true,
              onChanged: (_) => setState(() {}),
            ),
            Input(controller: _reason, label: t('Reason (optional)', 'Lý do (không bắt buộc)')),
            Text(
              t('Rules checked after you send', 'Điều kiện được kiểm tra sau khi gửi'),
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
            for (final rule in [
              t(
                'Same gender, both keep their Beds for the next Term',
                'Cùng giới tính, cả hai đều giữ giường cho kỳ sau',
              ),
              t('No overdue Invoices for either Student', 'Không ai có hoá đơn quá hạn'),
              t(
                'No price difference: each pays the next-Term fee of the Bed they get',
                'Không bù chênh lệch: mỗi người trả phí kỳ sau của giường mình nhận',
              ),
              t(
                'Your partner must accept before the request deadline, when the invitation expires',
                'Người kia phải đồng ý trước hạn gửi yêu cầu, khi lời mời hết hạn',
              ),
              t(
                'One invitation per Term: you can cancel it before the request deadline, but not send another',
                'Mỗi kỳ một lời mời: bạn có thể huỷ trước hạn gửi yêu cầu, nhưng không gửi lời mời khác',
              ),
              t('A swap or a room change, not both', 'Đổi chỗ hoặc đổi phòng, không được cả hai'),
            ])
              Text('• $rule', style: const TextStyle(color: Tokens.fgSecondary)),
            Alert(
              tone: Tone.info,
              title: t('One message for every problem', 'Một thông báo cho mọi trường hợp'),
              body: t(
                'If the code cannot be used for any reason, you see the same message: “This student cannot swap with you.”',
                'Nếu mã không dùng được vì bất kỳ lý do gì, bạn nhận cùng một thông báo: “Sinh viên này không thể hoán đổi với bạn.”',
              ),
            ),
            BusyButton(
              label: t('Send swap invitation', 'Gửi lời mời đổi chỗ'),
              busy: _busy,
              onPressed: _code.text.trim().isEmpty
                  ? null
                  : () async {
                      setState(() {
                        _busy = true;
                        _error = null;
                      });
                      try {
                        final reason = _reason.text.trim();
                        await Api.post('/swaps', {
                          'studentCode': _code.text.trim().toUpperCase(),
                          if (reason.isNotEmpty) 'reason': reason,
                        });
                        toast(
                          t(
                            'Swap invitation sent. If the code is eligible, they get your invitation.',
                            'Đã gửi lời mời. Nếu mã hợp lệ, người đó sẽ nhận được lời mời.',
                          ),
                        );
                        if (context.mounted) Navigator.pop(context, true);
                      } on ApiException catch (e) {
                        setState(() {
                          _error = e.message;
                          _busy = false;
                        });
                      }
                    },
            ),
          ],
        ),
        const _YourBedNextTerm(),
      ],
    );
  }
}

/// A swap invitation seen by the partner Student (web SCR-REQ-05): the Bed they give and get next Term, and Accept or
/// Decline. `GET /swap-invitations/{id}`, `POST /swap-invitations/{id}/respond { accept }`.
class SwapInvitationScreen extends StatelessWidget {
  const SwapInvitationScreen({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) {
    return SubPage(
      title: t('Swap invitation', 'Lời mời đổi chỗ'),
      body: Loader<Json>(
        fetch: () => Api.get('/swap-invitations/${Uri.encodeComponent(id)}'),
        builder: (context, inv, reload) {
          final open = inv.str('status') == 'Invited';
          Widget box(String name, Json? room) => Panel(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(name, style: const TextStyle(color: Tokens.fgTertiary)),
                Text(
                  roomBed(room?.str('room'), room?.str('bed')),
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                ),
                Text(
                  joinDot([
                    label(room?.str('roomTypeName')),
                    label(room?.str('roomClassName')),
                    if (room?.str('block') != null) t('Block ${room!.text('block')}', 'Tòa ${room.text('block')}'),
                  ]),
                  style: const TextStyle(color: Tokens.fgSecondary),
                ),
                if (room?.number('termPrice') != null)
                  Text(t('${money(room!.number('termPrice'))} next Term', '${money(room.number('termPrice'))} kỳ sau')),
              ],
            ),
          );
          Future<void> respond(bool accept) async {
            final ok = await attempt(
              () => Api.post('/swap-invitations/${Uri.encodeComponent(id)}/respond', {'accept': accept}),
              success: accept
                  ? (inv.flag('crossBlock')
                        ? t(
                            'Swap accepted. A Manager reviews the cross-Block swap.',
                            'Đã đồng ý. Quản lý sẽ xét việc đổi khác tòa.',
                          )
                        : t(
                            'Swap accepted. Staff review the swap and set the move date.',
                            'Đã đồng ý. Nhân viên sẽ xét và hẹn ngày chuyển.',
                          ))
                  : t(
                      'Swap declined. The other Student only sees that the invitation was not accepted.',
                      'Đã từ chối. Người kia chỉ thấy lời mời không được chấp nhận.',
                    ),
            );
            if (ok != null && context.mounted) Navigator.pop(context, true);
          }

          return Cards(
            children: [
              open
                  ? Alert(
                      tone: Tone.warning,
                      title: t(
                        'Reply by ${moment(inv.str('expiresAt'))}',
                        'Trả lời trước ${moment(inv.str('expiresAt'))}',
                      ),
                      body: t(
                        'If you do not reply in time, the invitation expires.',
                        'Nếu không trả lời kịp, lời mời sẽ hết hạn.',
                      ),
                    )
                  : Alert(
                      tone: Tone.info,
                      title: t(
                        'This invitation is ${label(inv.str('status'))}',
                        'Lời mời: ${label(inv.str('status'))}',
                      ),
                    ),
              Section(
                title: t(
                  'A Student wants to swap next-Term Beds with you',
                  'Một sinh viên muốn đổi giường kỳ sau với bạn',
                ),
                subtitle: t(
                  'Their name and code stay private until the swap is approved.',
                  'Tên và mã của họ được giữ kín tới khi việc đổi được duyệt.',
                ),
                children: [
                  box(t('You give', 'Bạn đưa'), inv.obj('give')),
                  box(t('You get', 'Bạn nhận'), inv.obj('get')),
                  Note(
                    t(
                      'No price difference: each of you pays the next-Term fee of the Bed you get. After approval you move at the start of ${inv.str('termName') ?? 'the next Term'}.',
                      'Không bù chênh lệch: mỗi người trả phí kỳ sau của giường mình nhận. Sau khi duyệt, bạn chuyển khi ${inv.str('termName') ?? 'kỳ sau'} bắt đầu.',
                    ),
                  ),
                ],
              ),
              if (open) ...[
                _OneAtATime(
                  builder: (busy, run) => Column(
                    spacing: 8,
                    children: [
                      BusyButton(
                        label: t('Accept swap', 'Đồng ý đổi'),
                        busy: busy,
                        onPressed: () async {
                          final ok = await confirm(
                            context,
                            title: t('Accept the swap?', 'Đồng ý đổi giường?'),
                            body: t(
                              'Once Staff approve it, your next-Term Bed is the one you get.',
                              'Khi nhân viên duyệt, giường kỳ sau của bạn là giường bạn nhận.',
                            ),
                            yes: t('Accept swap', 'Đồng ý đổi'),
                            no: t('Back', 'Quay lại'),
                          );
                          if (ok) await run(() => respond(true));
                        },
                      ),
                      BusyButton(
                        label: t('Decline', 'Từ chối'),
                        outlined: true,
                        busy: busy,
                        onPressed: () => run(() => respond(false)),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
