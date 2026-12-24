import 'package:flutter_test/flutter_test.dart';

import 'package:hanna_property/db/gym_db.dart';
import 'package:hanna_property/db/property_repo.dart';
import 'package:hanna_property/db/user_repository.dart';
import 'package:hanna_property/models/models.dart';
import 'package:hanna_property/models/property_models.dart';
import 'package:hanna_property/services/messaging.dart';
import 'package:hanna_property/services/perm.dart';
import 'package:hanna_property/services/session.dart';
import 'package:hanna_property/utils/fmt.dart';

import 'helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late String owner, buyer, dealer, prop, req;

  setUp(() async {
    await freshDb();
    owner = await ClientRepo.save(const Client(id: '', name: 'Rashid', phone: '0300-1111111'));
    buyer = await ClientRepo.save(const Client(id: '', name: 'Bilal', phone: '0301-2222222'));
    dealer = await ClientRepo.save(const Client(id: '', name: 'Kashif'));
    prop = await PropertyRepo.save(Property(id: '', type: 'house', area: 'Bhikhi', size: 5, demand: 10000000, minPrice: 9000000, ownerId: owner));
    req = await RequirementRepo.save(Requirement(id: '', clientId: buyer, type: 'house', areas: 'bhikhi', budgetMax: 10000000));
  });

  Deal deal({double price = 9500000, double share = 0}) => Deal(
      id: '', propertyId: prop, sellerId: owner, buyerId: buyer, requirementId: req, price: price, dealDate: Fmt.todayYmd(),
      commSeller: 95000, commBuyer: 95000, dealerId: share > 0 ? dealer : null, dealerShare: share);

  dynamic throwsMsg(String part) => throwsA(isA<ArgumentError>().having((e) => '${e.message}', 'message', contains(part)));

  test('poora sauda: token se mukammal tak, munafa sirf commission ka', () async {
    expect((await MatchRepo.find()).single.score, 100);
    final id = await DealRepo.create(deal(share: 40000));
    expect((await PropertyRepo.get(prop))!.status, 'token');
    expect(await MatchRepo.find(), isEmpty, reason: 'saude wali property match mein nahi');
    await expectLater(DealRepo.create(deal()), throwsMsg('not available'));

    await DealRepo.pay(dealId: id, side: 'price', amount: 500000, label: 'Token');
    await expectLater(DealRepo.pay(dealId: id, side: 'price', amount: 9000001), throwsMsg('left to pay'));
    await DealRepo.pay(dealId: id, side: 'price', amount: 9000000, label: 'Final');
    await DealRepo.pay(dealId: id, side: 'comm_seller', amount: 95000);
    await DealRepo.pay(dealId: id, side: 'dealer', amount: 40000);
    await ExpenseRepo.create(Expense(id: '', category: 'Fuel / Travel', amount: 5000, date: Fmt.todayYmd()));

    final d = (await DealRepo.get(id))!;
    expect([d.paid, d.balance, d.commDue, d.dealerDue], [9500000, 0, 95000, 0]);
    final r = await ReportRepo.between(Fmt.todayYmd(), Fmt.todayYmd());
    expect([r.commission, r.dealerPaid, r.expenses, r.profit], [95000, 40000, 5000, 50000]);

    await DealRepo.complete(id);
    expect((await PropertyRepo.get(prop))!.status, 'sold');
    expect((await RequirementRepo.list(clientId: buyer)).single.isOpen, isFalse);
    // Commission baad mein bhi aa sakti hai, qeemat nahi.
    await DealRepo.pay(dealId: id, side: 'comm_buyer', amount: 95000);
    expect(await ReportRepo.pending(), isEmpty);
    await expectLater(PropertyRepo.delete(prop), throwsMsg('deal record'));
    await expectLater(ClientRepo.delete(buyer), throwsMsg('deal'));
  });

  test('amanat: wapas ho to ada-shuda nahi rehti; pari ho to sauda band nahi hota', () async {
    final id = await DealRepo.create(deal());
    final p = await DealRepo.pay(dealId: id, side: 'price', amount: 500000, heldInOffice: true);
    expect((await DealRepo.get(id))!.held, 500000);
    await expectLater(DealRepo.complete(id), throwsMsg('held'));
    await expectLater(DealRepo.cancel(id, 'x'), throwsMsg('held'));
    await DealRepo.releaseHeld(p, toSeller: false);
    final d = (await DealRepo.get(id))!;
    expect([d.held, d.paid], [0, 0]);
    // Wapas ki hui raqam ki jagah nahi gherti.
    await DealRepo.pay(dealId: id, side: 'price', amount: 9500000);
  });

  test('cancel: record rehta hai, property wapas, commission wapas ho sakti hai', () async {
    final id = await DealRepo.create(deal());
    await DealRepo.pay(dealId: id, side: 'comm_buyer', amount: 50000);
    await expectLater(DealRepo.cancel(id, ' '), throwsMsg('reason'));
    await DealRepo.cancel(id, 'Buyer backed out');
    expect((await PropertyRepo.get(prop))!.status, 'available');
    final d = (await DealRepo.get(id))!;
    expect([d.status, d.commDue, d.commGot], ['cancelled', 0, 50000]);
    await expectLater(DealRepo.pay(dealId: id, side: 'comm_buyer', amount: 1), throwsMsg('cancelled'));
    await expectLater(DealRepo.pay(dealId: id, side: 'comm_buyer', amount: 60000, refund: true), throwsMsg('received'));
    await DealRepo.pay(dealId: id, side: 'comm_buyer', amount: 50000, refund: true);
    expect((await ReportRepo.between(Fmt.todayYmd(), Fmt.todayYmd())).commission, 0);
    await DealRepo.create(deal()); // dobara sauda ho sakta hai
  });

  test('void: mitti nahi, hisaab se nikalti hai', () async {
    final id = await DealRepo.create(deal());
    final p = await DealRepo.pay(dealId: id, side: 'price', amount: 500000);
    await DealRepo.voidPayment(p, 'Wrong amount');
    expect((await DealRepo.payments(id)).single.isVoid, isTrue);
    expect((await DealRepo.get(id))!.paid, 0);
  });

  test('edit: mil chuki raqam se kam nahi', () async {
    final id = await DealRepo.create(deal());
    await DealRepo.pay(dealId: id, side: 'comm_seller', amount: 95000);
    final d = (await DealRepo.get(id))!;
    await expectLater(
        DealRepo.edit(Deal(id: id, propertyId: prop, sellerId: owner, buyerId: buyer, price: d.price, dealDate: d.dealDate, commSeller: 50000)), throwsMsg('already received'));
  });

  test('ek saath do raseedein baqi se zyada nahi le saktin', () async {
    final id = await DealRepo.create(deal());
    final res = await Future.wait([
      for (var i = 0; i < 2; i++) DealRepo.pay(dealId: id, side: 'price', amount: 9500000).then((_) => true, onError: (_) => false),
    ]);
    expect(res.where((e) => e), hasLength(1));
    expect((await DealRepo.get(id))!.paid, 9500000);
  });

  test('kiraya: pehla mahina + security', () async {
    final h = await PropertyRepo.save(Property(id: '', purpose: 'rent', type: 'house', area: 'Bhikhi', demand: 25000, ownerId: owner));
    final id = await DealRepo.create(Deal(id: '', purpose: 'rent', propertyId: h, sellerId: owner, buyerId: buyer, price: 25000, security: 50000, dealDate: Fmt.todayYmd()));
    expect((await DealRepo.get(id))!.balance, 75000);
    await DealRepo.pay(dealId: id, side: 'price', amount: 75000);
    await DealRepo.complete(id);
    expect((await PropertyRepo.get(h))!.status, 'rented');
  });

  test('staff: property likh sakta hai, sauda / report nahi, aur khufia qeemat mehfooz rehti hai', () async {
    Session.role = 'reception';
    final p = (await PropertyRepo.get(prop))!;
    await PropertyRepo.save(Property(id: p.id, type: p.type, area: p.area, size: p.size, demand: 9900000, ownerId: p.ownerId));
    Session.role = 'admin';
    expect((await PropertyRepo.get(prop))!.minPrice, 9000000);
    Session.role = 'reception';
    await expectLater(DealRepo.create(deal()), throwsA(isA<PermissionDenied>()));
    await expectLater(DealRepo.list(), throwsA(isA<PermissionDenied>()));
    await expectLater(ReportRepo.between('2026-01-01', '2026-12-31'), throwsA(isA<PermissionDenied>()));
    await expectLater(PropertyRepo.delete(prop), throwsA(isA<PermissionDenied>()));
    await expectLater(GymDb.instance.softDelete('clients', buyer), throwsA(isA<PermissionDenied>()));
  });

  test('WhatsApp: malik ka naam, number aur akhri qeemat nahi jati', () async {
    final t = Messaging.propertyText((await PropertyRepo.get(prop))!, toName: 'Bilal');
    expect(t, contains('Rs 1 crore'));
    for (final secret in ['Rashid', '1111111', '90 lakh', '9,000,000']) {
      expect(t, isNot(contains(secret)));
    }
  });

  test('ek hi number do dafa pehchana jata hai', () async {
    expect((await ClientRepo.byPhone('+92 301 2222222'))?.id, buyer);
    expect(await ClientRepo.byPhone('0301-2222222', exceptId: buyer), isNull);
  });

  test('"pasand nahi" dobara nahi aata; bheja hua yaad rehta hai', () async {
    final m = (await MatchRepo.find()).single;
    await MatchRepo.mark(m, 'sent');
    expect((await MatchRepo.find()).single.outcome, 'sent');
    await MatchRepo.mark(m, 'rejected');
    expect(await MatchRepo.find(), isEmpty);
  });

  test('band mahine mein raqam nahi', () async {
    final id = await DealRepo.create(deal());
    await GymSettings.set('books_locked_until', Fmt.todayYmd());
    await expectLater(DealRepo.pay(dealId: id, side: 'price', amount: 1000), throwsMsg('closed'));
  });

  test('lakh / crore', () {
    expect(Fmt.lakh(4500000), '45 lakh');
    expect(Fmt.lakh(12500000), '1.25 crore');
    expect(Fmt.lakh(9999999), '1 crore');
    expect(Fmt.lakh(85000), '85,000');
    expect(Fmt.lakh(272500), '2.73 lakh');
  });
}
