import 'package:flutter/material.dart';

import '../../core/motion/haptics.dart';
import '../../core/usage_store.dart';
import '../categories/category.dart';
import '../workspaces/finance_repository.dart';
import 'movement_detail.dart';
import 'movement_repository.dart';
import 'movement_row.dart';
import 'movement_saved.dart';
import 'quick_add_sheet.dart';

/// Abrir un movimiento sin salir de una cuenta o de una categoría: su recibo, y desde
/// él corregirlo, repetirlo, cancelarlo o restaurarlo. Quien lo usa dice de dónde
/// salen los datos y qué hacer cuando algo cambia ([movementChanged]).
mixin MovementActions<T extends StatefulWidget> on State<T> {
  Workspace get receiptWorkspace;
  FinanceRepository get receiptFinance;

  /// Solo se abren recibos con él.
  MovementRepository? get receiptMovements;
  UsageStore? get receiptUsage;

  /// El recibo nombra las dos cuentas de una transferencia.
  List<Account> get receiptAccounts;
  Map<String, Category> get receiptCategories;

  /// Para que el icono vuele desde esta pantalla y no desde otra que quede detrás.
  String get flightScope;

  /// Se registró un movimiento al repetir otro.
  VoidCallback? get onMovementRecorded;

  /// Algo cambió, o pudo cambiar. También puede llegar con la pantalla ya cerrada.
  Future<void> movementChanged();

  String flightOf(Movement movement) => '$flightScope:${movement.id}';

  void openReceipt(Movement movement) => showMovementDetail(
    context,
    movement: movement,
    category: movementCategory(movement, receiptCategories),
    accounts: receiptAccounts,
    canWrite: receiptWorkspace.canWrite,
    flightId: flightOf(movement),
    onCorrect: () => _record(movement: movement),
    onRepeat: () => _record(template: movement),
    onCancel: () => _cancel(movement),
    onRestore: () => _restore(movement),
    onChanges: () => showMovementRevisions(
      context,
      repository: receiptMovements!,
      workspaceId: receiptWorkspace.id,
      movement: movement,
    ),
  );

  /// Corrige [movement] o registra otro como [template].
  Future<void> _record({Movement? movement, Movement? template}) async {
    SavedMovement? saved;
    await showQuickAdd(
      context,
      workspace: receiptWorkspace,
      finance: receiptFinance,
      repository: receiptMovements!,
      usage: receiptUsage,
      movement: movement,
      template: template,
      onSaved: (summary) => saved = summary,
    );
    if (mounted && template != null && saved != null) {
      onMovementRecorded?.call();
      showMovementSaved(
        context,
        saved!,
        repository: receiptMovements!,
        workspaceId: receiptWorkspace.id,
        onUndone: movementChanged,
      );
    }
    // Siempre: tras una respuesta incierta el servidor pudo guardar.
    await movementChanged();
  }

  Future<void> _cancel(Movement movement) async {
    if (!await confirmCancelMovement(context) || !mounted) return;
    try {
      await receiptMovements!.cancelMovement(receiptWorkspace.id, movement.id);
      Haptics.cancelled();
      if (mounted) offerMovementUndo(context, () => _restore(movement));
    } catch (error) {
      toast(movementErrorText(error));
    }
    await movementChanged();
  }

  /// También desde el «Deshacer» del aviso, que sigue ahí al salir de la pantalla.
  Future<void> _restore(Movement movement) async {
    String text;
    try {
      await receiptMovements!.restoreMovement(receiptWorkspace.id, movement.id);
      Haptics.saved();
      text = 'Movimiento restaurado';
    } catch (error) {
      text = restoreFailure(error);
    }
    toast(text);
    await movementChanged();
  }

  /// El de la app, no el de esta pantalla: un aviso puede llegar al salir.
  ScaffoldMessengerState? _messenger;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.maybeOf(context);
  }

  void toast(String text) => showNotice(SnackBar(content: Text(text)));

  void showNotice(SnackBar notice) {
    final messenger = _messenger;
    if (messenger == null || !messenger.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(notice);
  }
}
