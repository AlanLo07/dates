import 'dart:async';

import 'package:dates/models/surprise_gift.dart';
import 'package:dates/screens/anniversary/surprise_gift_editor.dart';
import 'package:dates/screens/anniversary/surprise_gifts_screen.dart';
import 'package:dates/services/auth_service.dart';
import 'package:dates/services/authenticated_http_client.dart' as http;
import 'package:dates/services/surprise_gifts_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'surprise_gifts_test.dart' show
    GiftTestClient, giftResponse, giftHttp, giftId;

Future<void> reveal(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    180,
    scrollable: find.byType(Scrollable).first,
    maxScrolls: 40,
  );
  await tester.pumpAndSettle();
}

Future<void> mountEditor(
  WidgetTester tester,
  SurpriseGiftsService service, {
  SurpriseGift? gift,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
    home: Builder(builder: (context) => Scaffold(
      body: Center(child: FilledButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => SurpriseGiftEditor(service: service, gift: gift),
        )),
        child: const Text('Abrir formulario'),
      )),
    )),
  ));
  await tester.tap(find.text('Abrir formulario'));
  await tester.pumpAndSettle();
}

Finder field(String key) => find.byKey(ValueKey('gift-field-$key'));

void main() {
  testWidgets('solo PATCH revela contenido y la sesion limpia los regalos', (tester) async {
    AuthService.instance.sessionState.value = true;
    addTearDown(() => AuthService.instance.sessionState.value = false);
    final client = GiftTestClient((request) async => request.method == 'PATCH'
        ? giftHttp(giftResponse(opened: true, version: 2))
        : giftHttp([giftResponse(canOpen: true)]));
    await tester.pumpWidget(MaterialApp(
      home: SurpriseGiftsScreen(service: SurpriseGiftsService(client: client)),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Mensaje secreto'), findsNothing);
    expect(find.text('Abrir regalo'), findsOneWidget);
    expect(client.requests.where((r) => r.method == 'PATCH'), isEmpty);
    await tester.tap(find.text('Abrir regalo'));
    await tester.pumpAndSettle();
    expect(client.requests.where((r) => r.method == 'PATCH').length, 1);
    expect(find.text('Mensaje secreto'), findsOneWidget);
    expect(find.text('Abrir regalo'), findsNothing);

    AuthService.instance.sessionState.value = false;
    await tester.pumpAndSettle();
    expect(find.text('Mensaje secreto'), findsNothing);
    expect(find.text('La sesión ha finalizado.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('el candado no se abre con el reloj y cancelar eliminar no llama DELETE', (tester) async {
    final client = GiftTestClient((_) async =>
        giftHttp([{...giftResponse(), 'date': '01-01-2020'}]));
    await tester.pumpWidget(MaterialApp(
      home: SurpriseGiftsScreen(service: SurpriseGiftsService(client: client)),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Abrir regalo'), findsNothing);
    expect(find.textContaining('Guardado hasta'), findsOneWidget);
    await tester.tap(find.byTooltip('Opciones del regalo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(client.requests.where((r) => r.method == 'DELETE'), isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('un listado fallido no se muestra como pareja sin regalos', (tester) async {
    final client = GiftTestClient((_) async => giftHttp({'error': 'Indisponible'}, 503));
    await tester.pumpWidget(MaterialApp(
      home: SurpriseGiftsScreen(service: SurpriseGiftsService(client: client)),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('HTTP 503'), findsOneWidget);
    expect(find.textContaining('Todavía no hay regalos.'), findsNothing);
    expect(find.text('Reintentar'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('editar una pista no envia secretos ocultos y bloquea envios dobles', (tester) async {
    final pending = Completer<http.Response>();
    final client = GiftTestClient((_) => pending.future);
    await mountEditor(
      tester,
      SurpriseGiftsService(client: client),
      gift: SurpriseGift.fromJson(giftResponse()),
    );
    await reveal(tester, field('hint'));
    await tester.enterText(field('hint'), 'Una pista nueva');
    await reveal(tester, find.text('Guardar regalo'));
    await tester.tap(find.text('Guardar regalo'));
    await tester.pump();
    expect(client.requests.single.method, 'PUT');
    expect(client.requests.single.json, {'hint': 'Una pista nueva', 'version': 1});
    expect(
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Guardando…')).onPressed,
      isNull,
    );
    pending.complete(giftHttp({...giftResponse(version: 2), 'hint': 'Una pista nueva'}));
    await tester.pumpAndSettle();
    expect(find.text('Abrir formulario'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('409 consulta sin reenviar y conserva el borrador hasta reconciliar', (tester) async {
    var puts = 0;
    final latest = {...giftResponse(version: 2), 'title': 'Título actualizado', 'hint': 'Otra pista'};
    final client = GiftTestClient((request) async {
      if (request.method == 'GET') return giftHttp(latest);
      puts++;
      return puts == 1
          ? giftHttp({'error': 'El regalo cambio; vuelve a consultarlo'}, 409)
          : giftHttp({...latest, 'version': 3, 'hint': 'Mi edición'});
    });
    await mountEditor(
      tester,
      SurpriseGiftsService(client: client),
      gift: SurpriseGift.fromJson(giftResponse()),
    );
    await reveal(tester, field('hint'));
    await tester.enterText(field('hint'), 'Mi edición');
    await reveal(tester, find.text('Guardar regalo'));
    await tester.tap(find.text('Guardar regalo'));
    await tester.pumpAndSettle();
    expect(puts, 1);
    expect(client.requests.where((r) => r.method == 'GET').length, 1);
    await reveal(tester, find.text('Revisé los cambios: reconciliar mi edición'));
    await tester.tap(find.text('Revisé los cambios: reconciliar mi edición'));
    await tester.pumpAndSettle();
    expect(puts, 1);
    await reveal(tester, find.text('Guardar regalo'));
    await tester.tap(find.text('Guardar regalo'));
    await tester.pumpAndSettle();
    expect(puts, 2);
    expect(client.requests.last.json, {'hint': 'Mi edición', 'version': 2});
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('quitar imagen y cancion ocultas requiere decisiones explicitas', (tester) async {
    final client = GiftTestClient((_) async => giftHttp(giftResponse(version: 2)));
    await mountEditor(
      tester,
      SurpriseGiftsService(client: client),
      gift: SurpriseGift.fromJson(giftResponse()),
    );
    await reveal(tester, find.text('Reemplazar Imagen'));
    await tester.tap(find.text('Reemplazar Imagen'));
    await tester.pumpAndSettle();
    await reveal(tester, find.text('Conservar canción actual'));
    await tester.tap(find.text('Conservar canción actual'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quitar canción').last);
    await tester.pumpAndSettle();
    await reveal(tester, find.text('Guardar regalo'));
    await tester.tap(find.text('Guardar regalo'));
    await tester.pumpAndSettle();
    expect(client.requests.single.json, {'imageUrl': '', 'song': null, 'version': 1});
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('crear para hoy en Mexico no envia POST', (tester) async {
    final client = GiftTestClient((_) async => giftHttp(giftResponse(), 201));
    await mountEditor(tester, SurpriseGiftsService(client: client));
    await tester.enterText(field('title'), 'Una sorpresa');
    tester.widget<TextFormField>(field('date')).controller!.text =
        formatGiftDate(giftMexicoToday(DateTime.now()));
    await reveal(tester, field('description'));
    await tester.enterText(field('description'), 'Un mensaje');
    await reveal(tester, find.text('Guardar regalo'));
    await tester.tap(find.text('Guardar regalo'));
    await tester.pumpAndSettle();
    expect(client.requests, isEmpty);
    await reveal(tester, field('date'));
    expect(
      find.text('Elige una fecha futura en Ciudad de México (no hoy).'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('POST incierto exige consultar el listado antes de permitir reintento', (tester) async {
    final client = GiftTestClient((request) async {
      if (request.method == 'POST') throw StateError('Sin respuesta');
      return giftHttp([]);
    });
    await mountEditor(tester, SurpriseGiftsService(client: client));
    await tester.enterText(field('title'), 'Una sorpresa nueva');
    tester.widget<TextFormField>(field('date')).controller!.text =
        formatGiftDate(giftMexicoToday(DateTime.now()).add(const Duration(days: 3)));
    await reveal(tester, field('description'));
    await tester.enterText(field('description'), 'Un mensaje');
    await reveal(tester, find.text('Guardar regalo'));
    await tester.tap(find.text('Guardar regalo'));
    await tester.pumpAndSettle();
    expect(client.requests.where((r) => r.method == 'POST').length, 1);
    expect(find.text('Confirmo que no aparece: permitir reintento'), findsNothing);
    await reveal(tester, find.text('Consultar listado antes de reintentar'));
    await tester.tap(find.text('Consultar listado antes de reintentar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ya revisé el listado'));
    await tester.pumpAndSettle();
    expect(client.requests.where((r) => r.method == 'GET').length, 1);
    expect(client.requests.where((r) => r.method == 'POST').length, 1);
    expect(find.text('Confirmo que no aparece: permitir reintento'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
