import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hanna_property/db/property_repo.dart';
import 'package:hanna_property/db/user_repository.dart';
import 'package:hanna_property/models/models.dart';
import 'package:hanna_property/models/property_models.dart';
import 'package:hanna_property/screens/about_screen.dart';
import 'package:hanna_property/screens/clients_screen.dart';
import 'package:hanna_property/screens/deals_screen.dart';
import 'package:hanna_property/screens/expenses_screen.dart';
import 'package:hanna_property/screens/home_shell.dart';
import 'package:hanna_property/screens/login_screen.dart';
import 'package:hanna_property/screens/matches_screen.dart';
import 'package:hanna_property/screens/properties_screen.dart';
import 'package:hanna_property/screens/reports_screen.dart';
import 'package:hanna_property/screens/settings_screen.dart';
import 'package:hanna_property/services/pdf_service.dart';
import 'package:hanna_property/services/session.dart';
import 'package:hanna_property/theme/theme_manager.dart';
import 'package:hanna_property/utils/fmt.dart';
import 'package:hanna_property/utils/loc.dart';

import 'helpers.dart';

/// Har screen asal data ke saath khulti hai: crash / overflow (peeli-kali patti) ho to test fail.
/// `SHOTS=folder flutter test test/screens_test.dart` => tasveerein aur PDF bhi us folder mein.
final _shots = Platform.environment['SHOTS'] ?? '';

late String house, plot, bilal, openDeal, doneDeal;

Future<void> seed() async {
  await GymSettings.set('gym_name', 'Al Madina Estate');
  await GymSettings.set('gym_phone', '0300-0000000');
  await GymSettings.set('gym_address', 'Main Bazar, Sample City');
  Future<String> c(String n, String p, [Set<String> r = const {}]) => ClientRepo.save(Client(id: '', name: n, phone: p, roles: r, cnic: '00000-0000000-0', address: 'Street 1'));
  final rashid = await c('Rashid Mehmood', '0300-1111111'), saima = await c('Saima Bibi', '0302-3333333');
  bilal = await c('Bilal Ahmed', '0301-2222222');
  final usman = await c('Usman Tariq', '0303-4444444'), dealer = await c('Kashif Dealer', '0304-5555555', {'dealer'});
  Future<String> p(String type, String area, double size, String unit, double demand, String owner, {String purpose = 'sale', double min = 0, int beds = 0, String title = '', String f = ''}) =>
      PropertyRepo.save(Property(id: '', type: type, area: area, city: 'Sheikhupura', address: 'Plot 24, Street 3', size: size, unit: unit, demand: demand, minPrice: min, ownerId: owner, purpose: purpose, beds: beds, title: title, features: f));
  house = await p('house', 'Housing Colony', 5, 'marla', 9500000, rashid, min: 9000000, beds: 3, f: 'Corner, gas, 30 ft road');
  plot = await p('plot', 'Civil Lines', 10, 'marla', 12500000, saima);
  final agri = await p('agri', 'Bhikhi', 2, 'acre', 8000000, saima);
  final shop = await p('shop', 'Main Bazar', 1.5, 'marla', 45000, rashid, purpose: 'rent');
  await RequirementRepo.save(Requirement(id: '', clientId: bilal, type: 'house', areas: 'Housing Colony, Civil Lines', sizeMin: 5, sizeMax: 7, budgetMax: 10000000, followUp: Fmt.todayYmd()));
  await RequirementRepo.save(Requirement(id: '', clientId: usman, type: 'any', areas: 'Jinnah Park', sizeMin: 5, sizeMax: 5, budgetMin: 7000000, budgetMax: 9000000));
  await RequirementRepo.save(Requirement(id: '', clientId: usman, type: 'shop', purpose: 'rent', budgetMax: 50000));
  final today = Fmt.today();
  openDeal = await DealRepo.create(Deal(id: '', propertyId: plot, sellerId: saima, buyerId: usman, price: 12000000, dealDate: Fmt.todayYmd(),
      transferDate: Fmt.ymd(today.add(const Duration(days: 5))), commSeller: 120000, commBuyer: 120000, dealerId: dealer, dealerShare: 60000, notes: 'Buyer pays the registry cost. Balance on transfer day.'));
  await DealRepo.pay(dealId: openDeal, side: 'price', amount: 500000, label: 'Token', heldInOffice: true);
  await DealRepo.pay(dealId: openDeal, side: 'price', amount: 2500000, label: 'Bayana', method: 'Bank Transfer');
  await DealRepo.pay(dealId: openDeal, side: 'comm_seller', amount: 120000);
  doneDeal = await DealRepo.create(Deal(id: '', propertyId: agri, sellerId: saima, buyerId: bilal, price: 7800000, dealDate: Fmt.todayYmd(), commSeller: 78000, commBuyer: 78000));
  await DealRepo.pay(dealId: doneDeal, side: 'price', amount: 7800000, label: 'Final payment');
  await DealRepo.pay(dealId: doneDeal, side: 'comm_buyer', amount: 78000);
  await DealRepo.complete(doneDeal);
  await ExpenseRepo.create(Expense(id: '', category: 'Office rent', amount: 25000, date: Fmt.todayYmd()));
  await ExpenseRepo.create(Expense(id: '', category: 'Fuel / Travel', amount: 8000, date: Fmt.todayYmd()));
  expect(shop, isNotEmpty);
}

Future<void> loadFonts() async {
  final dir = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  Future<void> f(String family, List<String> files) async {
    final l = FontLoader(family);
    var any = false;
    for (final p in files) {
      if (!File(p).existsSync()) continue;
      any = true;
      l.addFont(Future.value(ByteData.sublistView(File(p).readAsBytesSync())));
    }
    if (any) await l.load();
  }

  await f('Roboto', [for (final w in ['Regular', 'Medium', 'Bold', 'Black']) '$dir/Roboto-$w.ttf']);
  await f('MaterialIcons', ['$dir/MaterialIcons-Regular.otf']);
  await f('NotoNastaliqUrdu', ['assets/fonts/NotoNastaliqUrdu-Regular.ttf']);
}

void main() {
  setUpAll(loadFonts);

  Future<void> open(WidgetTester t, String name, Widget w, {Size size = const Size(360, 780), bool urdu = false, bool dark = true, double scroll = 0}) async {
    t.view.physicalSize = size * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    Loc.language.value = urdu ? 'ur' : 'en';
    ThemeManager.isDark.value = dark;
    final theme = ThemeManager.buildTheme();
    final key = GlobalKey();
    await t.runAsync(() async {
      await t.pumpWidget(RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme.copyWith(textTheme: theme.textTheme.apply(fontFamilyFallback: ['NotoNastaliqUrdu'])),
          builder: (_, c) => DefaultTextStyle.merge(
              style: const TextStyle(fontFamilyFallback: ['NotoNastaliqUrdu']),
              child: Directionality(textDirection: urdu ? TextDirection.rtl : TextDirection.ltr, child: c!)),
          home: w,
        ),
      ));
      for (var i = 0; i < 12; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 40));
        await t.pump(const Duration(milliseconds: 100));
      }
    });
    if (scroll > 0) {
      await t.drag(find.byType(ListView).first, Offset(0, -scroll));
      await t.pump(const Duration(milliseconds: 400));
    }
    expect(t.takeException(), isNull, reason: name);
    if (_shots.isNotEmpty) await expectLater(find.byKey(key), matchesGoldenFile('$_shots/$name.png'));
    await t.pumpWidget(const SizedBox());
  }

  testWidgets('screens khulti hain (English, Urdu, light, dark, PC)', (t) async {
    await t.runAsync(() async {
      await freshDb();
      await seed();
    });
    await open(t, '01_home', const HomeShell());
    await open(t, '02_home_ur', const HomeShell(), urdu: true, dark: false);
    await open(t, '03_home_pc', const HomeShell(), size: const Size(1280, 800));
    await open(t, '04_properties', const PropertiesScreen());
    await open(t, '05_property', PropertyDetailScreen(house));
    await open(t, '06_property_form', const PropertyFormScreen(), dark: false);
    await open(t, '07_matches', const MatchesScreen());
    await open(t, '08_matches_ur', const MatchesScreen(), urdu: true);
    await open(t, '09_clients', const ClientsScreen());
    await open(t, '10_client', ClientDetailScreen(bilal), dark: false);
    await open(t, '11_deals', const DealsScreen(initialStatus: ''));
    await open(t, '12_deal', DealDetailScreen(openDeal));
    await open(t, '13_deal_b', DealDetailScreen(openDeal), scroll: 560);
    await open(t, '14_deal_ur', DealDetailScreen(openDeal), urdu: true, dark: false);
    final p = await t.runAsync(() => PropertyRepo.get(house));
    await open(t, '15_deal_form', DealFormScreen(property: p!));
    await open(t, '16_reports', const ReportsScreen());
    await open(t, '17_expenses', const ExpensesScreen());
    await open(t, '18_settings', const SettingsScreen(), scroll: 420);
    await open(t, '19_more', const MoreScreen());
    await open(t, '24_about', const AboutScreen());
    await open(t, '25_about_b', const AboutScreen(), scroll: 700);
    await open(t, '26_about_ur', const AboutScreen(), urdu: true, dark: false);
    Session.role = 'reception';
    await open(t, '20_home_staff', const HomeShell());
    await open(t, '21_property_staff', PropertyDetailScreen(house));
    Session.role = 'admin';
    await t.runAsync(() => freshDb());
    await open(t, '22_empty_home', const HomeShell());
    await open(t, '23_first_run', const LoginScreen());
  });

  testWidgets('raseed aur sauda parchi PDF', (t) async {
    await t.runAsync(() async {
      await freshDb();
      await seed();
      final d = (await DealRepo.get(openDeal))!;
      final pays = await DealRepo.payments(openDeal);
      final files = {
        'receipt.pdf': await PdfService.receipt(d, pays.first),
        'commission.pdf': await PdfService.receipt(d, pays.last),
        'slip.pdf': await PdfService.dealSlip(d, pays, seller: await ClientRepo.get(d.sellerId), buyer: await ClientRepo.get(d.buyerId)),
      };
      files.forEach((n, b) {
        expect(b.length, greaterThan(1000));
        if (_shots.isNotEmpty) File('$_shots/$n').writeAsBytesSync(b);
      });
    });
  });
}
