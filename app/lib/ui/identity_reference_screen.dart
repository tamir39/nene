import '../l10n/nene_language.dart';

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/face_check.dart';
import '../data/identity_repository.dart';
import '../data/reference_photo_source.dart';
import '../identity_controller.dart';
import '../session_controller.dart';
import 'nene_brand.dart';
import 'nene_components.dart';

final _referenceNotice = RegExp(
  r'^This coursework demo stores one private reference photo for officer review(?: and later identity-check development)?\. Acceptance is not completed eKYC or proof of live presence\. Access expires after (\d+) days; expired and abandoned files are removed when local maintenance runs\. Use only agreed test images(?:; do not submit real customer data)?\.$',
);

String _noticeText(BuildContext context, String notice) {
  final match = _referenceNotice.firstMatch(notice);
  if (match == null) return context.tr(notice);
  return context.tr(
    'Nene stores one private photo for review and future identity checks. Photo approval alone does not verify your identity or presence. Access ends after {days} days. Maintenance removes expired and unused photos. Use agreed test photos only.',
    {'days': match[1]!},
  );
}

/// This screen stays inside the authenticated workspace; it never pushes a
/// route above the sign-in boundary or retains images between visits.
class IdentityReferenceScreen extends StatefulWidget {
  const IdentityReferenceScreen({
    super.key,
    required this.session,
    required this.repository,
    required this.photos,
    required this.faceCheck,
    this.customerId,
  });
  final SessionController session;
  final IdentityRepository repository;
  final ReferencePhotoSource photos;
  final FaceCheck faceCheck;
  final String? customerId;

  @override
  State<IdentityReferenceScreen> createState() =>
      _IdentityReferenceScreenState();
}

class _IdentityReferenceScreenState extends State<IdentityReferenceScreen> {
  late final IdentityController _flow;
  final _reason = TextEditingController();
  bool _acknowledged = false;
  bool _association = false;
  bool? _confirmingReview;
  int? _reviewVersion;

  @override
  void initState() {
    super.initState();
    _flow = IdentityController(
      session: widget.session,
      repository: widget.repository,
      photos: widget.photos,
      faceCheck: widget.faceCheck,
      customerId: widget.customerId,
    );
    _flow.addListener(_changed);
    unawaited(_flow.load());
  }

  void _changed() {
    if (_reviewVersion != _flow.summary?.version) {
      _reviewVersion = _flow.summary?.version;
      _association = false;
      _confirmingReview = null;
      _reason.clear();
    }
  }

  @override
  void dispose() {
    _flow.removeListener(_changed);
    _flow.dispose();
    _reason.dispose();
    super.dispose();
  }

  void _confirmReview(bool accept) {
    final reason = _reason.text.trim();
    if (!accept && (reason.length < 5 || reason.length > 500)) return;
    FocusScope.of(context).unfocus();
    setState(() => _confirmingReview = accept);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _flow,
    builder: (context, _) {
      final value = _flow.summary;
      final photo = _flow.captured?.bytes ?? _flow.evidence;
      final blocked = _flow.blocked;
      final canStart = value?.allowedActions.contains('start') ?? false;
      final canCapture = value?.allowedActions.contains('capture') ?? false;
      final canReview =
          _flow.officer &&
          (value?.allowedActions.contains('accept_reference') ?? false);
      return SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: nenePageWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  NenePageIntro(
                    title: context.tr('Identity reference'),
                    icon: _flow.officer
                        ? Icons.badge_outlined
                        : Icons.verified_user_outlined,
                    description: _flow.officer
                        ? null
                        : context.tr(
                            'Your officer reviews this private photo for future checks.',
                          ),
                  ),
                  _statusCard(value),
                  if (_flow.busy || _flow.capturing) ...[
                    const SizedBox(height: 16),
                    LinearProgressIndicator(
                      semanticsLabel: context.tr('Working on your photo'),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _flow.checkingFace
                          ? context.tr('Checking your photo…')
                          : _flow.capturing
                          ? context.tr('Choose a photo or cancel.')
                          : context.tr('Please wait…'),
                      style: const TextStyle(color: NeneColors.muted),
                    ),
                  ],
                  if (_flow.message != null) ...[
                    const SizedBox(height: 16),
                    _Notice(
                      context.tr(_flow.message!),
                      icon: Icons.info_outline_rounded,
                    ),
                  ],
                  if (_flow.error != null) ...[
                    const SizedBox(height: 16),
                    _Notice(
                      context.tr(_flow.error!),
                      icon: Icons.error_outline_rounded,
                      error: true,
                    ),
                  ],
                  if (_flow.canRetry) ...[
                    const SizedBox(height: 16),
                    _Panel(
                      tone: NeneSurfaceTone.subtle,
                      children: [
                        _IconText(
                          Icons.sync_problem_rounded,
                          context.tr(
                            'Can’t confirm the result. Retry the same request.',
                          ),
                        ),
                        const SizedBox(height: 14),
                        FilledButton(
                          onPressed: _flow.retry,
                          child: Text(context.tr('Retry last action')),
                        ),
                      ],
                    ),
                  ],
                  if (canStart && value != null) ...[
                    const SizedBox(height: 24),
                    SectionTitle(context.tr('Privacy notice')),
                    _Panel(
                      children: [
                        Text(_noticeText(context, value.noticeText)),
                        const Divider(height: 28),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: _acknowledged,
                          onChanged: blocked
                              ? null
                              : (v) =>
                                    setState(() => _acknowledged = v ?? false),
                          title: Text(
                            _flow.officer
                                ? context.tr(
                                    'The customer asked for help and accepted this notice.',
                                  )
                                : context.tr(
                                    'I accept this notice and will use an approved test photo.',
                                  ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: blocked || !_acknowledged
                              ? null
                              : () => _flow.start(acknowledged: _acknowledged),
                          child: Text(
                            value.status == 'not_started'
                                ? context.tr('Start reference')
                                : context.tr('Continue with a new reference'),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (photo != null || canCapture) ...[
                    const SizedBox(height: 24),
                    SectionTitle(
                      photo == null
                          ? context.tr('Reference photo')
                          : _flow.captured != null
                          ? context.tr('Photo preview · not uploaded')
                          : context.tr('Private reference photo'),
                    ),
                    _Panel(
                      children: [
                        photo == null
                            ? const _EmptyFrame()
                            : _PrivatePhoto(bytes: photo),
                        ..._faceCheckFeedback(),
                        if (canCapture) ...[
                          const SizedBox(height: 14),
                          _IconText(
                            Icons.photo_size_select_large_rounded,
                            context.tr(
                              'Use a clear JPEG or PNG up to 10 MiB and 4096 × 4096 pixels.',
                            ),
                            muted: true,
                          ),
                          if (kIsWeb) ...[
                            const SizedBox(height: 8),
                            _IconText(
                              Icons.web_rounded,
                              context.tr(
                                'Choose a photo on the web. Uploading does not verify live capture.',
                              ),
                              muted: true,
                            ),
                          ],
                          ..._captureActions(value!, photo, blocked),
                        ],
                      ],
                    ),
                  ],
                  if (value?.status == 'submitted' && !_flow.officer) ...[
                    const SizedBox(height: 16),
                    _IconText(
                      Icons.hourglass_top_rounded,
                      context.tr(
                        'Your officer will review the photo. Check here for the result.',
                      ),
                      muted: true,
                    ),
                  ],
                  if (canReview) ..._officerReview(value!, blocked),
                  if (value?.status == 'reference_accepted' &&
                      !_flow.mustCheckStatus) ...[
                    const SizedBox(height: 16),
                    _IconText(
                      Icons.info_outline_rounded,
                      context.tr(
                        'Photo accepted for future checks. This does not complete eKYC or approve payments.',
                      ),
                      muted: true,
                    ),
                  ],
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  /// Current state at a glance, with the status refresh beside it.
  Widget _statusCard(IdentitySummary? value) {
    final label = value == null
        ? (_flow.busy
              ? context.tr('Checking status')
              : context.tr('Status not confirmed'))
        : _flow.mustCheckStatus
        ? context.tr('Status not confirmed')
        : context.tr(value.label);
    final (
      icon,
      background,
      foreground,
      tone,
    ) = value == null || _flow.mustCheckStatus
        ? (
            Icons.sync_problem_rounded,
            Colors.white,
            NeneColors.ink,
            NeneSurfaceTone.subtle,
          )
        : switch (value.status) {
            'draft' => (
              Icons.photo_camera_outlined,
              Colors.white,
              NeneColors.ink,
              NeneSurfaceTone.subtle,
            ),
            'submitted' => (
              Icons.hourglass_top_rounded,
              Colors.white,
              NeneColors.ink,
              NeneSurfaceTone.subtle,
            ),
            'needs_changes' when value.expired => (
              Icons.timer_off_outlined,
              NeneColors.line,
              NeneColors.muted,
              NeneSurfaceTone.neutral,
            ),
            'needs_changes' => (
              Icons.edit_note_rounded,
              NeneColors.errorSurface,
              Theme.of(context).colorScheme.error,
              NeneSurfaceTone.neutral,
            ),
            'reference_accepted' => (
              Icons.check_circle_outline_rounded,
              NeneColors.successSurface,
              NeneColors.positive,
              NeneSurfaceTone.subtle,
            ),
            _ => (
              Icons.portrait_outlined,
              Colors.white,
              NeneColors.ink,
              NeneSurfaceTone.subtle,
            ),
          };
    return _Panel(
      tone: tone,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 6),
      children: [
        Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: background,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: foreground, size: 26),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (value != null)
                    Text(
                      value.customerName,
                      style: const TextStyle(
                        color: NeneColors.muted,
                        fontSize: 13.5,
                      ),
                    ),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      label,
                      key: const ValueKey('reference-status'),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (value?.correctionReason != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: value!.expired
                  ? NeneColors.surfaceSubtle
                  : NeneColors.errorSurface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('Correction reason'),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: NeneColors.muted,
                  ),
                ),
                const SizedBox(height: 4),
                Text(value.correctionReason!),
              ],
            ),
          ),
        ],
        if (value?.expiresAt != null && !value!.expired) ...[
          const SizedBox(height: 12),
          _IconText(
            Icons.schedule_rounded,
            context.tr('Photo access expires {date}.', {
              'date': _date(value.expiresAt!),
            }),
            muted: true,
          ),
        ],
        const Divider(height: 24),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _flow.busy || _flow.capturing ? null : _flow.load,
            icon: const Icon(Icons.refresh_rounded, size: 20),
            label: Text(context.tr('Check status')),
          ),
        ),
      ],
    );
  }

  /// A refused photo is already discarded: say why and how to retake it.
  /// Without a detector the photo is allowed, and the note names who checks it.
  List<Widget> _faceCheckFeedback() {
    final rejection = _flow.faceRejection;
    if (rejection != null) {
      final (icon, reason) = switch (rejection) {
        FaceCheckResult.multipleFaces => (
          Icons.group_outlined,
          context.tr(
            'More than one face found. Only {person} should be in the photo.',
            {'person': context.tr(_flow.officer ? 'the customer' : 'you')},
          ),
        ),
        FaceCheckResult.faceTooSmall => (
          Icons.zoom_in_rounded,
          context.tr(
            _flow.officer
                ? 'Face too small. Move closer so the customer\'s face fills more of the photo.'
                : 'Face too small. Move closer so your face fills more of the photo.',
          ),
        ),
        _ => (
          Icons.face_retouching_off_outlined,
          context.tr('No face found. Use good light and face the camera.'),
        ),
      };
      return [
        const SizedBox(height: 14),
        _Notice(
          '$reason\n${context.tr('This photo was not kept. Retake it to continue.')}',
          icon: icon,
          error: true,
        ),
      ];
    }
    final note = _flow.captured == null
        ? null
        : switch (_flow.capturedFaceCheck) {
            FaceCheckResult.unavailable => context.tr(
              'The face check runs in the Android app. An officer still reviews this photo.',
            ),
            FaceCheckResult.failed => context.tr(
              'The face check could not run on this photo. An officer still reviews it.',
            ),
            _ => null,
          };
    return [
      if (note != null) ...[
        const SizedBox(height: 14),
        _IconText(Icons.info_outline_rounded, note, muted: true),
      ],
    ];
  }

  List<Widget> _captureActions(
    IdentitySummary value,
    Uint8List? photo,
    bool blocked,
  ) {
    final captureLabel = kIsWeb
        ? context.tr('Choose photo')
        : photo == null && _flow.faceRejection == null
        ? context.tr('Take photo')
        : context.tr('Retake photo');
    final captureIcon = Icon(
      kIsWeb ? Icons.add_photo_alternate_outlined : Icons.camera_alt_outlined,
    );
    final submit =
        _flow.captured == null && value.allowedActions.contains('submit');
    // With nothing to save or submit, taking the photo is the next step.
    final captureIsPrimary = _flow.captured == null && !submit;
    return [
      const SizedBox(height: 16),
      if (submit) ...[
        Text(
          context.tr(
            'Check the name and photo. Ask an officer to correct any name error.',
          ),
          style: TextStyle(color: NeneColors.muted),
        ),
        const SizedBox(height: 12),
      ],
      captureIsPrimary
          ? FilledButton.icon(
              onPressed: blocked ? null : _flow.capture,
              icon: captureIcon,
              label: Text(captureLabel),
            )
          : OutlinedButton.icon(
              onPressed: blocked ? null : _flow.capture,
              icon: captureIcon,
              label: Text(captureLabel),
            ),
      if (_flow.captured != null) ...[
        const SizedBox(height: 10),
        FilledButton(
          onPressed: blocked ? null : _flow.upload,
          child: Text(context.tr('Save photo privately')),
        ),
      ],
      if (submit) ...[
        const SizedBox(height: 10),
        FilledButton(
          onPressed: blocked || _flow.evidence == null ? null : _flow.submit,
          child: Text(context.tr('Submit reference')),
        ),
      ],
      const SizedBox(height: 14),
      _IconText(
        Icons.support_agent_rounded,
        _flow.officer
            ? context.tr(
                'No camera? Ask the customer to submit from their device.',
              )
            : context.tr('For help with the photo or name, ask your officer.'),
        muted: true,
      ),
    ];
  }

  List<Widget> _officerReview(IdentitySummary value, bool blocked) => [
    const SizedBox(height: 28),
    SectionTitle(context.tr('Officer review'), trailing: _OfficerPill()),
    _Panel(
      children: [
        _IconText(
          Icons.compare_outlined,
          context.tr('Compare the photo with the customer in front of you.'),
        ),
        const SizedBox(height: 16),
        if (_confirmingReview != null) ...[
          _Notice(
            context.tr(
              '{decision} for {name}, revision {revision}?\n\n{reason}',
              {
                'decision': context.tr(
                  _confirmingReview!
                      ? 'Accept reference'
                      : 'Request correction',
                ),
                'name': value.customerName,
                'revision': value.revision ?? '—',
                'reason': _confirmingReview!
                    ? context.tr(
                        'Accept only if this photo belongs to the customer. This does not complete eKYC.',
                      )
                    : _reason.text.trim(),
              },
            ),
            icon: _confirmingReview!
                ? Icons.how_to_reg_outlined
                : Icons.edit_note_rounded,
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: blocked
                ? null
                : () => _flow.review(
                    accept: _confirmingReview!,
                    associationConfirmed: _association,
                    reason: _reason.text.trim(),
                  ),
            child: Text(context.tr('Confirm review decision')),
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: blocked
                ? null
                : () => setState(() => _confirmingReview = null),
            child: Text(context.tr('Back to review')),
          ),
        ] else ...[
          Material(
            color: NeneColors.surfaceSubtle,
            borderRadius: BorderRadius.circular(14),
            child: CheckboxListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              controlAffinity: ListTileControlAffinity.leading,
              value: _association,
              onChanged: blocked || _flow.evidence == null
                  ? null
                  : (v) => setState(() => _association = v ?? false),
              title: Text(
                context.tr(
                  'I’ve checked that the photo belongs to this customer.',
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: blocked || !_association || _flow.evidence == null
                ? null
                : () => _confirmReview(true),
            child: Text(context.tr('Accept reference')),
          ),
          const Divider(height: 44),
          TextField(
            controller: _reason,
            enabled: !blocked,
            minLines: 2,
            maxLines: 5,
            maxLength: 500,
            decoration: InputDecoration(
              labelText: context.tr('Correction reason'),
              helperText: context.tr('Enter a reason (5–500 characters).'),
              helperMaxLines: 4,
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: blocked || _reason.text.trim().length < 5
                ? null
                : () => _confirmReview(false),
            icon: const Icon(Icons.edit_note_rounded),
            label: Text(context.tr('Request correction')),
          ),
        ],
      ],
    ),
  ];
}

String _date(DateTime date) {
  final local = date.toLocal();
  return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
}

/// One identity task or reference status surface.
class _Panel extends StatelessWidget {
  const _Panel({
    required this.children,
    this.tone = NeneSurfaceTone.neutral,
    this.padding = const EdgeInsets.all(18),
  });
  final List<Widget> children;
  final NeneSurfaceTone tone;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => NeneSurface(
    tone: tone,
    padding: padding,
    child: Material(
      type: MaterialType.transparency,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

class _IconText extends StatelessWidget {
  const _IconText(this.icon, this.text, {this.muted = false});
  final IconData icon;
  final String text;
  final bool muted;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(
        icon,
        size: muted ? 18 : 20,
        color: muted ? NeneColors.muted : NeneColors.ink,
      ),
      SizedBox(width: muted ? 10 : 12),
      Expanded(
        child: Text(
          text,
          style: TextStyle(
            color: muted ? NeneColors.muted : NeneColors.ink,
            fontSize: muted ? 13 : null,
          ),
        ),
      ),
    ],
  );
}

class _Notice extends StatelessWidget {
  const _Notice(this.text, {required this.icon, this.error = false});
  final String text;
  final IconData icon;
  final bool error;
  @override
  Widget build(BuildContext context) {
    final color = error ? Theme.of(context).colorScheme.error : NeneColors.ink;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: error ? NeneColors.errorSurface : NeneColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: TextStyle(color: error ? color : NeneColors.ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OfficerPill extends StatelessWidget {
  const _OfficerPill();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: NeneColors.surfaceSubtle,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.badge_outlined, size: 14, color: NeneColors.ink),
        SizedBox(width: 5),
        Text(
          context.tr('Officer only'),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: NeneColors.ink,
          ),
        ),
      ],
    ),
  );
}

/// Placeholder frame shown before a photo exists.
class _EmptyFrame extends StatelessWidget {
  const _EmptyFrame();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: NeneColors.surfaceSubtle,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: NeneColors.line),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: SizedBox.square(
              dimension: 68,
              child: Icon(
                Icons.center_focus_weak_rounded,
                size: 34,
                color: NeneColors.ink,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            context.tr('No photo yet'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: NeneColors.muted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    ),
  );
}

class _PrivatePhoto extends StatefulWidget {
  const _PrivatePhoto({required this.bytes});
  final Uint8List bytes;
  @override
  State<_PrivatePhoto> createState() => _PrivatePhotoState();
}

class _PrivatePhotoState extends State<_PrivatePhoto> {
  late MemoryImage _provider = MemoryImage(widget.bytes);
  @override
  void didUpdateWidget(_PrivatePhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.bytes, widget.bytes)) {
      unawaited(_provider.evict());
      _provider = MemoryImage(widget.bytes);
    }
  }

  @override
  void dispose() {
    unawaited(_provider.evict());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: NeneColors.surfaceSubtle,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: NeneColors.line),
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image(
        image: _provider,
        height: 240,
        fit: BoxFit.contain,
        semanticLabel: context.tr(
          'Private reference photo for the selected customer',
        ),
        frameBuilder: (_, child, frame, wasSynchronouslyLoaded) =>
            frame != null || wasSynchronouslyLoaded
            ? child
            : SizedBox(
                height: 240,
                child: Center(
                  child: CircularProgressIndicator(
                    semanticsLabel: context.tr('Loading private photo'),
                  ),
                ),
              ),
        errorBuilder: (_, _, _) => SizedBox(
          height: 120,
          child: Center(
            child: Text(
              context.tr('Photo unavailable. Check status before reviewing.'),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    ),
  );
}
