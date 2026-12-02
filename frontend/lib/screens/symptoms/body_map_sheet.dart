import 'package:flutter/material.dart';

import '../../core/i18n/lang.dart';
import '../../core/theme/app_colors.dart';

/// "Where does it hurt?": tap the body (front or back), choose what you feel, and the app writes the
/// sentence for the symptom checker ("Pain in my lower right abdomen"). Easier than typing, especially
/// for older people or anyone who does not know the medical name of a body part.
///
/// Returns the text to put in the message box, or null.
Future<String?> showBodyMapSheet(BuildContext context) => showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => const _BodyMapSheet(),
    );

/// One tappable part of the body, drawn on a 200 x 432 grid.
class _Part {
  const _Part(this.id, this.en, this.ur, this.rect, {this.oval = false, this.radius = 14});
  final String id;
  final String en;
  final String ur;
  final Rect rect;
  final bool oval;
  final double radius;

  bool contains(Offset p) {
    if (oval) {
      final c = rect.center;
      final dx = (p.dx - c.dx) / (rect.width / 2), dy = (p.dy - c.dy) / (rect.height / 2);
      return dx * dx + dy * dy <= 1;
    }
    return RRect.fromRectAndRadius(rect, Radius.circular(radius)).contains(p);
  }

  Path path() => oval
      ? (Path()..addOval(rect))
      : (Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius))));
}

const _w = 200.0, _h = 432.0;

// Front view: the person faces you, so THEIR right side is on YOUR left.
const _front = [
  _Part('head', 'head', 'سر', Rect.fromLTWH(72, 4, 56, 64), oval: true),
  _Part('throat', 'neck / throat', 'گردن / گلا', Rect.fromLTWH(87, 69, 26, 19), radius: 7),
  _Part('chest', 'chest', 'سینہ', Rect.fromLTWH(56, 90, 88, 58), radius: 20),
  _Part('upper_abd', 'upper abdomen (stomach)', 'پیٹ کا اوپری حصہ (معدہ)', Rect.fromLTWH(60, 150, 80, 42), radius: 9),
  _Part('lower_abd_r', 'lower right abdomen', 'پیٹ کا نچلا دایاں حصہ', Rect.fromLTWH(60, 194, 39, 44), radius: 9),
  _Part('lower_abd_l', 'lower left abdomen', 'پیٹ کا نچلا بایاں حصہ', Rect.fromLTWH(101, 194, 39, 44), radius: 9),
  _Part('pelvis', 'groin / pelvis', 'پیڑو', Rect.fromLTWH(66, 240, 68, 24), radius: 11),
  _Part('arm_r', 'right arm', 'دایاں بازو', Rect.fromLTWH(30, 94, 23, 150), radius: 11),
  _Part('arm_l', 'left arm', 'بایاں بازو', Rect.fromLTWH(147, 94, 23, 150), radius: 11),
  _Part('hand_r', 'right hand', 'دایاں ہاتھ', Rect.fromLTWH(28, 246, 27, 28), oval: true),
  _Part('hand_l', 'left hand', 'بایاں ہاتھ', Rect.fromLTWH(145, 246, 27, 28), oval: true),
  _Part('thigh_r', 'right thigh', 'دائیں ران', Rect.fromLTWH(68, 266, 30, 72), radius: 13),
  _Part('thigh_l', 'left thigh', 'بائیں ران', Rect.fromLTWH(102, 266, 30, 72), radius: 13),
  _Part('knee_r', 'right knee', 'دایاں گھٹنا', Rect.fromLTWH(68, 340, 30, 26), oval: true),
  _Part('knee_l', 'left knee', 'بایاں گھٹنا', Rect.fromLTWH(102, 340, 30, 26), oval: true),
  _Part('shin_r', 'right lower leg', 'دائیں پنڈلی', Rect.fromLTWH(70, 368, 26, 44), radius: 11),
  _Part('shin_l', 'left lower leg', 'بائیں پنڈلی', Rect.fromLTWH(104, 368, 26, 44), radius: 11),
  _Part('foot_r', 'right foot', 'دایاں پاؤں', Rect.fromLTWH(62, 413, 34, 16), oval: true),
  _Part('foot_l', 'left foot', 'بایاں پاؤں', Rect.fromLTWH(104, 413, 34, 16), oval: true),
];

// Back view: you see the person's back, so THEIR left side is on YOUR left.
const _back = [
  _Part('head_b', 'back of the head', 'سر کا پچھلا حصہ', Rect.fromLTWH(72, 4, 56, 64), oval: true),
  _Part('neck_b', 'back of the neck', 'گردن کا پچھلا حصہ', Rect.fromLTWH(87, 69, 26, 19), radius: 7),
  _Part('upper_back', 'upper back', 'کمر کا اوپری حصہ', Rect.fromLTWH(56, 90, 88, 70), radius: 20),
  _Part('flank_l', 'left side of the back (kidney area)', 'کمر کا بایاں حصہ (گردے کی جگہ)',
      Rect.fromLTWH(56, 162, 15, 52), radius: 7),
  _Part('lower_back', 'lower back', 'کمر کا نچلا حصہ', Rect.fromLTWH(73, 162, 54, 52), radius: 9),
  _Part('flank_r', 'right side of the back (kidney area)', 'کمر کا دایاں حصہ (گردے کی جگہ)',
      Rect.fromLTWH(129, 162, 15, 52), radius: 7),
  _Part('hips', 'buttocks / hips', 'کولہے', Rect.fromLTWH(64, 216, 72, 48), radius: 16),
  _Part('arm_lb', 'left arm', 'بایاں بازو', Rect.fromLTWH(30, 94, 23, 150), radius: 11),
  _Part('arm_rb', 'right arm', 'دایاں بازو', Rect.fromLTWH(147, 94, 23, 150), radius: 11),
  _Part('hand_lb', 'left hand', 'بایاں ہاتھ', Rect.fromLTWH(28, 246, 27, 28), oval: true),
  _Part('hand_rb', 'right hand', 'دایاں ہاتھ', Rect.fromLTWH(145, 246, 27, 28), oval: true),
  _Part('thigh_lb', 'back of the left thigh', 'بائیں ران کا پچھلا حصہ', Rect.fromLTWH(68, 266, 30, 72), radius: 13),
  _Part('thigh_rb', 'back of the right thigh', 'دائیں ران کا پچھلا حصہ', Rect.fromLTWH(102, 266, 30, 72), radius: 13),
  _Part('knee_lb', 'behind the left knee', 'بائیں گھٹنے کے پیچھے', Rect.fromLTWH(68, 340, 30, 26), oval: true),
  _Part('knee_rb', 'behind the right knee', 'دائیں گھٹنے کے پیچھے', Rect.fromLTWH(102, 340, 30, 26), oval: true),
  _Part('calf_l', 'left calf', 'بائیں پنڈلی کا پچھلا حصہ', Rect.fromLTWH(70, 368, 26, 44), radius: 11),
  _Part('calf_r', 'right calf', 'دائیں پنڈلی کا پچھلا حصہ', Rect.fromLTWH(104, 368, 26, 44), radius: 11),
  _Part('heel_l', 'left heel', 'بائیں ایڑی', Rect.fromLTWH(62, 413, 34, 16), oval: true),
  _Part('heel_r', 'right heel', 'دائیں ایڑی', Rect.fromLTWH(104, 413, 34, 16), oval: true),
];

/// What the person feels: (English sentence start, preposition, Urdu word).
const _feelings = [
  ('Pain', 'in', 'درد'),
  ('Swelling', 'in', 'سوجن'),
  ('Itching or rash', 'on', 'خارش / دانے'),
  ('Burning', 'in', 'جلن'),
  ('Numbness or weakness', 'in', 'سن ہونا / کمزوری'),
  ('An injury', 'to', 'چوٹ'),
];

class _BodyMapSheet extends StatefulWidget {
  const _BodyMapSheet();

  @override
  State<_BodyMapSheet> createState() => _BodyMapSheetState();
}

class _BodyMapSheetState extends State<_BodyMapSheet> {
  bool _backView = false;
  int _feeling = 0;
  final List<_Part> _picked = [];

  List<_Part> get _parts => _backView ? _back : _front;

  void _tap(Offset local, Size box) {
    final scale = box.height / _h;
    final dx = (box.width - _w * scale) / 2;
    final p = Offset((local.dx - dx) / scale, local.dy / scale);
    for (final part in _parts.reversed) {
      if (part.contains(p)) {
        setState(() {
          final i = _picked.indexWhere((x) => x.id == part.id);
          if (i >= 0) {
            _picked.removeAt(i);
          } else if (_picked.length < 4) {
            _picked.add(part);
          }
        });
        return;
      }
    }
  }

  String _sentence() {
    final f = _feelings[_feeling];
    if (Lang.instance.urdu) return '${f.$3}: ${_picked.map((p) => p.ur).join('، ')}';
    final names = _picked.map((p) => p.en).toList();
    final joined = names.length == 1
        ? names.first
        : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
    return '${f.$1} ${f.$2} my $joined';
  }

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.sizeOf(context).height * 0.46;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text(tr('Where is the problem?'),
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.deep)),
        const SizedBox(height: 4),
        Text(
            _backView
                ? tr('Back view: the person\'s left side is on your left.')
                : tr('Front view: the person\'s right side is on your left.'),
            style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
        const SizedBox(height: 10),
        Center(
          child: SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, label: Text(tr('Front')), icon: const Icon(Icons.person_outline)),
              ButtonSegment(value: true, label: Text(tr('Back')), icon: const Icon(Icons.flip_camera_android)),
            ],
            selected: {_backView},
            onSelectionChanged: (s) => setState(() => _backView = s.first),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: maxH.clamp(260.0, 420.0),
          child: LayoutBuilder(
            builder: (context, c) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => _tap(d.localPosition, c.biggest),
              child: CustomPaint(
                size: c.biggest,
                painter: _BodyPainter(
                  parts: _parts,
                  picked: {for (final p in _picked) p.id},
                  fill: AppColors.mint,
                  line: AppColors.softGreen,
                  selected: AppColors.critical,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (_picked.isEmpty)
          Text(tr('Tap the body where you feel it (up to 4 places).'),
              textAlign: TextAlign.center, style: TextStyle(color: AppColors.textMuted))
        else
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final p in _picked)
              InputChip(
                label: Text(Lang.instance.urdu ? p.ur : p.en),
                onDeleted: () => setState(() => _picked.remove(p)),
              ),
          ]),
        const SizedBox(height: 12),
        Text(tr('What do you feel there?'), style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.deep)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (var i = 0; i < _feelings.length; i++)
            ChoiceChip(
              label: Text(Lang.instance.urdu ? _feelings[i].$3 : _feelings[i].$1),
              selected: _feeling == i,
              onSelected: (_) => setState(() => _feeling = i),
            ),
        ]),
        const SizedBox(height: 14),
        if (_picked.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text('“${_sentence()}”',
                style: TextStyle(fontStyle: FontStyle.italic, color: AppColors.text)),
          ),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: AppColors.header, minimumSize: const Size.fromHeight(50)),
          icon: const Icon(Icons.check_rounded),
          label: Text(tr('Add to my message')),
          onPressed: _picked.isEmpty ? null : () => Navigator.pop(context, _sentence()),
        ),
      ]),
    );
  }
}

class _BodyPainter extends CustomPainter {
  _BodyPainter({required this.parts, required this.picked, required this.fill, required this.line, required this.selected});

  final List<_Part> parts;
  final Set<String> picked;
  final Color fill;
  final Color line;
  final Color selected;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.height / _h;
    canvas.save();
    canvas.translate((size.width - _w * scale) / 2, 0);
    canvas.scale(scale);
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = line;
    for (final p in parts) {
      final on = picked.contains(p.id);
      final path = p.path();
      canvas.drawPath(path, Paint()..color = on ? selected.withValues(alpha: 0.75) : fill);
      canvas.drawPath(path, on ? (Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..color = selected) : border);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BodyPainter old) =>
      old.parts != parts || old.picked.length != picked.length || !old.picked.containsAll(picked) ||
      old.fill != fill || old.selected != selected;
}
