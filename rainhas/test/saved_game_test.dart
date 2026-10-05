import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rainhas/game/levels.dart';
import 'package:rainhas/l10n/l10n.dart';
import 'package:rainhas/screens/queens_game_screen.dart';
import 'package:rainhas/screens/tour_game_screen.dart';
import 'package:rainhas/services/progress.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget home) => MaterialApp(
  locale: const Locale('pt'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: home,
);

Future<void> _phone(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  test('olho limita a 2 estrelas', () {
    expect(starsFor(0), 3);
    expect(starsFor(0, attacksShown: true), 2);
    expect(starsFor(1, attacksShown: true), 2);
    expect(starsFor(2, attacksShown: true), 1);
  });

  testWidgets('rainhas: partida volta de onde parou', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await Progress.load();
    await _phone(tester);
    final semantics = tester.ensureSemantics();
    final level = LevelRef(GameMode.queens, GameMode.queens.sizes.first, 3);

    await tester.pumpWidget(_app(QueensGameScreen.challenge(level: level)));
    await tester.pump(const Duration(seconds: 1));
    int queens() => find.bySemanticsLabel(RegExp('rainha')).evaluate().length;
    final queensBefore = queens();
    tester.semantics.tap(find.semantics.byLabel(RegExp(r', vazia$')).first);
    await tester.pump(const Duration(seconds: 1));
    final queensAfter = queens();
    expect(queensAfter, queensBefore + 1);

    // Sai da tela (ou recarrega a página) e abre de novo.
    await tester.pumpWidget(const SizedBox());
    expect(Progress.instance.savedGame(level.key)?.cells.length, 1);
    await tester.pumpWidget(_app(QueensGameScreen.challenge(level: level)));
    await tester.pump(const Duration(seconds: 1));
    expect(queens(), queensAfter);
    expect(find.text('Partida retomada de onde você parou'), findsOneWidget);

    // Reiniciar apaga a partida salva.
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Recomeçar'));
    await tester.pump(const Duration(seconds: 1));
    expect(Progress.instance.savedGame(level.key), isNull);
    semantics.dispose();
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('olho ligado na fase: aviso e fica salvo na partida', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'show_attacks': true});
    await Progress.load();
    await _phone(tester);
    final level = LevelRef(GameMode.queens, GameMode.queens.sizes.first, 2);
    await tester.pumpWidget(_app(QueensGameScreen.challenge(level: level)));
    await tester.pump(const Duration(seconds: 1));
    expect(
      find.text('Casas atacadas usadas · máximo 2 estrelas'),
      findsOneWidget,
    );
    // Desligar o olho não devolve a terceira estrela.
    await tester.tap(find.byIcon(Icons.visibility));
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.text('Casas atacadas usadas · máximo 2 estrelas'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('passeio: caminho salvo é retomado', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await Progress.load();
    await _phone(tester);
    final semantics = tester.ensureSemantics();
    final level = LevelRef(GameMode.tour, GameMode.tour.sizes.first, 1);
    await tester.pumpWidget(_app(TourGameScreen(level: level)));
    await tester.pump(const Duration(seconds: 1));
    for (var i = 0; i < 2; i++) {
      tester.semantics.tap(
        find.semantics.byLabel(RegExp('dá para pular aqui')).first,
      );
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pumpWidget(const SizedBox());
    expect(Progress.instance.savedGame(level.key)?.cells.length, 3);
    await tester.pumpWidget(_app(TourGameScreen(level: level)));
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('3 / '), findsOneWidget);
    semantics.dispose();
    await tester.pump(const Duration(seconds: 3));
  });
}
