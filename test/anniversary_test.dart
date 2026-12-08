import 'package:dates/models/anniversary_moment.dart';
import 'package:dates/models/anniversary_timeline_entry.dart';
import 'package:dates/models/fecha.dart';
import 'package:dates/models/recuerdos.dart';
import 'package:dates/utils/anniversary_progress.dart';
import 'package:dates/widgets/anniversary/anniversary_presentation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AnniversaryProgress', () {
    test('no adelanta el tercer aniversario y cambia el dia exacto', () {
      final start = DateTime(2023, 12, 18);
      final before = AnniversaryProgress(
        startDate: start,
        now: DateTime(2026, 12, 17, 23, 59),
      );
      final anniversary = AnniversaryProgress(
        startDate: start,
        now: DateTime(2026, 12, 18),
      );
      final after = AnniversaryProgress(
        startDate: start,
        now: DateTime(2027, 1, 18),
      );

      expect(before.label, '2 años y 11 meses juntos');
      expect(before.daysToNextMilestone, 1);
      expect(before.isAnnualAnniversary, isFalse);
      expect(anniversary.label, '3 años juntos');
      expect(anniversary.isAnnualAnniversary, isTrue);
      expect(anniversary.daysTogether, 1096);
      expect(anniversary.nextMilestone, DateTime.utc(2027, 1, 18));
      expect(after.label, '3 años y 1 mes juntos');
      expect(after.isMonthlyAnniversary, isTrue);
      expect(after.isAnnualAnniversary, isFalse);
    });

    group('AnniversaryTimelineEntry', () {
      test('combina por fecha sin duplicar recuerdos por sus fotos', () {
        final entries = AnniversaryTimelineEntry.fromCalendar(
          recuerdos: [
            const Recuerdo(
              id: 'memory',
              title: 'Un recuerdo',
              description: 'Nuestra aventura',
              date: '12-07-2025',
              imagesPath: ['first.jpg', 'second.jpg'],
              imagePath: 'first.jpg',
            ),
            const Recuerdo(
              id: 'no-photo',
              title: 'Sin foto',
              description: 'También cuenta',
              date: '12-07-2025',
            ),
          ],
          eventos: [
            EventoImportante(
              id: 'future',
              title: 'Lo que viene',
              description: '',
              date: '18-12-2027',
            ),
            EventoImportante(
              id: 'past',
              title: 'Un evento',
              description: '',
              date: '18-12-2023',
            ),
          ],
        );

        expect(entries.map((entry) => entry.title), [
          'Un evento',
          'Un recuerdo',
          'Sin foto',
          'Lo que viene',
        ]);
        expect(entries[1].imageUrls, ['first.jpg', 'second.jpg']);
        expect(entries[2].imageUrls, isEmpty);
        expect(entries.last.kind, AnniversaryEntryKind.event);
      });

      test('rechaza fechas invalidas de eventos y conserva el estado vacio', () {
        expect(
          () => AnniversaryTimelineEntry.fromCalendar(
            recuerdos: const [],
            eventos: [
              EventoImportante(
                id: 'bad',
                title: 'Fecha incorrecta',
                description: '',
                date: '31-02-2026',
              ),
            ],
          ),
          throwsFormatException,
        );
        expect(
          AnniversaryTimelineEntry.fromCalendar(
            recuerdos: const [],
            eventos: const [],
          ),
          isEmpty,
        );
      });
    });

    test('ajusta meses cortos sin perder el dia original', () {
      final february = AnniversaryProgress(
        startDate: DateTime(2024, 1, 31),
        now: DateTime(2024, 2, 29),
      );
      final march = AnniversaryProgress(
        startDate: DateTime(2024, 1, 31),
        now: DateTime(2024, 3, 30),
      );
      final leapYear = AnniversaryProgress(
        startDate: DateTime(2024, 2, 29),
        now: DateTime(2025, 2, 28),
      );

      expect(february.completedMonths, 1);
      expect(february.isMonthlyAnniversary, isTrue);
      expect(february.nextMilestone, DateTime.utc(2024, 3, 31));
      expect(march.completedMonths, 1);
      expect(march.daysToNextMilestone, 1);
      expect(leapYear.label, '1 año juntos');
      expect(leapYear.isAnnualAnniversary, isTrue);
    });

    test('cuenta dias de calendario y maneja fechas futuras sin negativos', () {
      final firstDay = AnniversaryProgress(
        startDate: DateTime(2026, 12, 18, 18),
        now: DateTime(2026, 12, 19, 1),
      );
      final future = AnniversaryProgress(
        startDate: DateTime(2026, 12, 18),
        now: DateTime(2026, 12, 17),
      );

      expect(firstDay.label, '1 día juntos');
      expect(future.daysTogether, 0);
      expect(future.completedMonths, 0);
      expect(future.daysToNextMilestone, 1);
      expect(future.isMonthlyAnniversary, isFalse);
    });
  });

  group('AnniversaryMoment', () {
    test('ordena recuerdos y conserva todas las fotos y recuerdos sin foto', () {
      final moments = AnniversaryMoment.fromRecuerdos([
        const Recuerdo(
          id: 'later',
          title: 'Viaje',
          description: 'El mar',
          date: '18-12-2026',
          imagesPath: ['first.jpg', 'second.jpg'],
          imagePath: 'first.jpg',
        ),
        const Recuerdo(
          id: 'earlier',
          title: 'El inicio',
          description: 'Nosotros',
          date: '18-12-2023',
        ),
      ]);

      expect(moments.map((m) => m.title), ['El inicio', 'Viaje', 'Viaje']);
      expect(moments.map((m) => m.imageUrl), ['', 'first.jpg', 'second.jpg']);
      expect(moments.last.description, 'El mar');
    });

    test('rechaza fechas invalidas en lugar de omitir recuerdos', () {
      expect(
        () => AnniversaryMoment.fromRecuerdos([
          const Recuerdo(
            id: 'bad',
            title: 'Fecha pendiente',
            description: '',
            date: '31-02-2026',
          ),
        ]),
        throwsFormatException,
      );
    });
  });

  final moments = [
    AnniversaryMoment(
      date: DateTime(2023, 12, 18),
      title: 'El inicio',
      description: 'Nuestra primera página.',
      imageUrl: '',
      emoji: '\u2764',
    ),
    AnniversaryMoment(
      date: DateTime(2024, 1, 18),
      title: 'Otra aventura',
      description: 'Seguimos caminando.',
      imageUrl: '',
      emoji: '\u2764',
    ),
  ];

  Future<void> mount(
    WidgetTester tester, {
    required Size size,
    required List<AnniversaryMoment> items,
    double textScale = 1,
    List<AnniversaryTimelineEntry> timeline = const [],
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(textScale),
              disableAnimations: true,
            ),
            child: AnniversaryPresentation(
              startDate: DateTime(2023, 12, 18),
              now: DateTime(2026, 12, 18),
              moments: items,
              timeline: timeline,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('en movil permite swipe, flechas y deshabilita los extremos', (
    tester,
  ) async {
    await mount(tester, size: const Size(390, 844), items: moments);
    await tester.tap(find.byTooltip('Descubrir nuestros momentos'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('3 años juntos'), findsOneWidget);
    expect(
      tester.widget<IconButton>(find.byTooltip('Momento anterior')).onPressed,
      isNull,
    );

    await tester.drag(find.byType(PageView), const Offset(-320, 0));
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
    expect(
      tester.widget<IconButton>(find.byTooltip('Siguiente momento')).onPressed,
      isNull,
    );
    await tester.ensureVisible(find.byTooltip('Momento anterior'));
    await tester.tap(find.byTooltip('Momento anterior'));
    await tester.pumpAndSettle();
    expect(find.text('1 / 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('escritorio y texto ampliado no producen desbordamientos', (
    tester,
  ) async {
    await mount(
      tester,
      size: const Size(1280, 900),
      items: moments,
      textScale: 2,
    );
    await tester.ensureVisible(find.byType(PageView));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byTooltip('Siguiente momento'));
    await tester.tap(find.byTooltip('Siguiente momento'));
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('album vacio y actualizacion de la lista son seguros', (
    tester,
  ) async {
    await mount(tester, size: const Size(320, 700), items: moments, textScale: 2);
    await tester.ensureVisible(find.byTooltip('Siguiente momento'));
    await tester.tap(find.byTooltip('Siguiente momento'));
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);

    await mount(tester, size: const Size(320, 700), items: [moments.first]);
    expect(find.text('1 / 1'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await mount(tester, size: const Size(320, 700), items: const []);
    expect(find.byType(PageView), findsNothing);
    expect(find.textContaining('Aquí comienza nuestro álbum.'), findsOneWidget);
    expect(find.text('Escuchar nuestra música'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('la galeria final muestra solo fotos de recuerdos del calendario', (
    tester,
  ) async {
    final items = [
      moments.first,
      AnniversaryMoment(
        date: DateTime(2025, 6, 12),
        title: 'Primer recuerdo',
        description: 'Una foto del calendario.',
        imageUrl: 'https://example.com/recuerdo-1.jpg',
        emoji: '\u2764',
      ),
      AnniversaryMoment(
        date: DateTime(2025, 7, 12),
        title: 'Otro día especial',
        description: 'Otra foto del calendario.',
        imageUrl: 'https://example.com/recuerdo-2.jpg',
        emoji: '\u2764',
      ),
    ];
    await mount(tester, size: const Size(390, 844), items: items);

    await tester.ensureVisible(find.text('03 / FOTOS DE NUESTRO CALENDARIO'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('anniversary-photo-gallery')), findsOneWidget);
    expect(find.byKey(const ValueKey('anniversary-gallery-photo-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('anniversary-gallery-photo-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('anniversary-gallery-photo-2')), findsNothing);
    expect(find.text('Todavía no hay fotos para mostrar.'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('linea del tiempo filtra hitos y marca hoy y el futuro', (
    tester,
  ) async {
    final timeline = [
      AnniversaryTimelineEntry(
        date: DateTime(2025, 6, 12),
        title: 'Recuerdo del camino',
        description: 'Una historia que vale la pena recordar.',
        kind: AnniversaryEntryKind.memory,
      ),
      AnniversaryTimelineEntry(
        date: DateTime(2026, 12, 18),
        title: 'Celebración de hoy',
        description: '',
        kind: AnniversaryEntryKind.event,
      ),
      AnniversaryTimelineEntry(
        date: DateTime(2027, 1, 18),
        title: 'Nuestro próximo hito',
        description: '',
        kind: AnniversaryEntryKind.event,
      ),
    ];
    for (final size in [const Size(320, 700), const Size(1280, 900)]) {
      await mount(
        tester,
        size: size,
        items: const [],
        timeline: timeline,
        textScale: 2,
      );
      final title = find.text('Nuestra línea del tiempo.');
      await tester.ensureVisible(title);
      await tester.pumpAndSettle();
      expect(find.text('Recuerdo del camino'), findsOneWidget);
      expect(find.text('HOY'), findsOneWidget);
      expect(find.text('POR VIVIR'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Eventos'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Eventos'));
      await tester.pumpAndSettle();
      expect(find.text('Recuerdo del camino'), findsNothing);
      expect(find.text('Celebración de hoy'), findsOneWidget);

      await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Recuerdos'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Recuerdos'));
      await tester.pumpAndSettle();
      expect(find.text('Recuerdo del camino'), findsOneWidget);
      expect(find.text('Nuestro próximo hito'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}
