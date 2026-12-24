import 'package:flutter_test/flutter_test.dart' hide Matcher;

import 'package:hanna_property/models/property_models.dart';
import 'package:hanna_property/services/matcher.dart';

void main() {
  const p = Property(id: 'p', type: 'house', area: 'Housing Colony', city: 'Sheikhupura', size: 5, demand: 9500000, ownerId: 'o');
  Requirement r({String type = 'house', String areas = 'housing colony', double lo = 5, double hi = 5, double max = 10000000, String purpose = 'sale', String client = 'c', double marla = 225, String unit = 'marla'}) =>
      Requirement(id: 'r', clientId: client, type: type, areas: areas, sizeMin: lo, sizeMax: hi, budgetMax: max, purpose: purpose, marlaSqft: marla, unit: unit);

  test('sab theek ho to 100', () => expect(Matcher.check(p, r())!.score, 100));
  test('type / purpose lazmi', () {
    expect(Matcher.check(p, r(type: 'plot')), isNull);
    expect(Matcher.check(p, r(purpose: 'rent')), isNull);
    expect(Matcher.check(p, r(type: 'any')), isNotNull);
  });
  test('budget: 10% upar tak dikhta hai, us se upar nahi', () {
    final near = Matcher.check(p, r(max: 9000000))!;
    expect(near.budgetOk, isFalse);
    expect(near.score, lessThan(100));
    expect(Matcher.check(p, r(max: 8000000)), isNull);
  });
  test('ilaqa na mile to kam number, ghaib nahi', () {
    final m = Matcher.check(p, r(areas: 'Bhikhi, Farooqabad'))!;
    expect(m.areaOk, isFalse);
    expect(m.score, 60);
    expect(Matcher.check(p, r(areas: 'Bhikhi, housing-COLONY'))!.areaOk, isTrue);
    expect(Matcher.check(p, r(areas: ''))!.score, 100);
  });
  test('raqba: marla ginti par, kanal = 20 marla', () {
    expect(Matcher.check(p, r(marla: 272.25))!.sizeOk, isTrue);
    expect(Matcher.check(p, r(lo: 7, hi: 10)), isNull);
    expect(Matcher.check(p, r(lo: 0.25, hi: 0.25, unit: 'kanal'))!.sizeOk, isTrue);
    expect(Matcher.check(p, r(lo: 1125, hi: 1125, unit: 'sqft'))!.sizeOk, isTrue);
    expect(Matcher.check(p, r(lo: 0, hi: 10)), isNull, reason: 'sirf "10 marla tak" = 10 ke aas paas');
    expect(Matcher.check(p, r(lo: 3, hi: 0))!.sizeOk, isTrue);
  });
  test('malik ko apni property nahi, bik chuki nahi', () {
    expect(Matcher.check(p, r(client: 'o')), isNull);
    expect(Matcher.check(const Property(id: 'x', type: 'house', status: 'sold'), r()), isNull);
  });
  test('acre = 8 kanal purane marla se', () => expect(LandSize.sqft(8, 'kanal', 272.25), LandSize.sqft(1, 'acre', 225)));
}
