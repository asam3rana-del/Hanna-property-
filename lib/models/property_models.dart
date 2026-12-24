import '../db/gym_db.dart';
import '../utils/fmt.dart';
import '../utils/loc.dart';

/// Fehrist (key, English, Urdu) — DB mein sirf key jati hai.
class Labels {
  Labels._();

  static const types = <(String, String, String)>[
    ('plot', 'Plot', 'پلاٹ'),
    ('house', 'House', 'مکان'),
    ('flat', 'Flat', 'فلیٹ'),
    ('shop', 'Shop', 'دکان'),
    ('commercial', 'Commercial', 'کمرشل'),
    ('agri', 'Farm land', 'زرعی زمین'),
    ('other', 'Other', 'دیگر'),
  ];

  static const units = <(String, String, String)>[
    ('marla', 'Marla', 'مرلہ'),
    ('kanal', 'Kanal', 'کنال'),
    ('acre', 'Acre', 'ایکڑ'),
    ('sqyd', 'Sq yard', 'مربع گز'),
    ('sqft', 'Sq ft', 'مربع فٹ'),
  ];

  static const roles = <(String, String, String)>[
    ('buyer', 'Buyer', 'خریدار'),
    ('seller', 'Seller', 'فروخت کنندہ'),
    ('tenant', 'Tenant', 'کرایہ دار'),
    ('landlord', 'Landlord', 'مالک مکان'),
    ('dealer', 'Dealer', 'ڈیلر'),
  ];

  static const propertyStatuses = <(String, String, String)>[
    ('available', 'Available', 'دستیاب'),
    ('token', 'In deal', 'سودا جاری'),
    ('sold', 'Sold', 'فروخت'),
    ('rented', 'Rented', 'کرائے پر'),
    ('withdrawn', 'Withdrawn', 'واپس لی'),
  ];

  static const dealStatuses = <(String, String, String)>[
    ('open', 'Open', 'جاری'),
    ('completed', 'Completed', 'مکمل'),
    ('cancelled', 'Cancelled', 'منسوخ'),
  ];

  static String _of(List<(String, String, String)> l, String k) {
    for (final e in l) {
      if (e.$1 == k) return Loc.t(e.$2, e.$3);
    }
    return k;
  }

  static String en(List<(String, String, String)> l, String k) {
    for (final e in l) {
      if (e.$1 == k) return e.$2;
    }
    return k;
  }

  static List<(String, String)> options(List<(String, String, String)> l) => [for (final e in l) (e.$1, Loc.t(e.$2, e.$3))];

  static String type(String k) => k == 'any' ? Loc.t('any type', 'کوئی بھی') : _of(types, k);
  static String unit(String k) => _of(units, k);
  static String role(String k) => _of(roles, k);
  static String propertyStatus(String k) => _of(propertyStatuses, k);
  static String dealStatus(String k) => _of(dealStatuses, k);
  static String purpose(String k) => k == 'rent' ? Loc.t('Rent', 'کرایہ') : Loc.t('Sale', 'فروخت');
}

/// Raqba: marla / kanal / acre / gaz / sq ft. Marla ka size ilaqe ke hisaab se alag hota hai.
class LandSize {
  LandSize._();

  static double sqft(double size, String unit, double marlaSqft) {
    switch (unit) {
      case 'marla':
        return size * marlaSqft;
      case 'kanal':
        return size * 20 * marlaSqft;
      case 'acre':
        return size * 43560;
      case 'sqyd':
        return size * 9;
      default:
        return size;
    }
  }

  static bool _marlaBased(String u) => u == 'marla' || u == 'kanal';

  /// Do raqbe barabar muqable ke liye ek hi paimane mein. Dono marla / kanal mein hon to marla ginte hain
  /// ("5 marla" mangne wale ke liye 5 marla ka plot theek hai, chahe society ka marla 225 ho ya 272).
  static (double, double) comparable(double a, String ua, double ma, double b, String ub, double mb) {
    if (_marlaBased(ua) && _marlaBased(ub)) return (ua == 'kanal' ? a * 20 : a, ub == 'kanal' ? b * 20 : b);
    return (sqft(a, ua, ma), sqft(b, ub, mb));
  }

  static String text(double size, String unit, {bool english = false}) =>
      '${Fmt.area(size)} ${english ? Labels.en(Labels.units, unit) : Labels.unit(unit)}';
}

class Client {
  final String id, code, name, fatherName, phone, phone2, cnic, address, notes;
  final Set<String> roles;
  final int propertyCount, openRequirements;

  const Client({
    required this.id,
    this.code = '',
    required this.name,
    this.fatherName = '',
    this.phone = '',
    this.phone2 = '',
    this.cnic = '',
    this.address = '',
    this.notes = '',
    this.roles = const {},
    this.propertyCount = 0,
    this.openRequirements = 0,
  });

  bool get isDealer => roles.contains('dealer');

  factory Client.fromMap(Map<String, Object?> m) => Client(
        id: mStr(m, 'id'),
        code: mStr(m, 'code'),
        name: mStr(m, 'name'),
        fatherName: mStr(m, 'father_name'),
        phone: mStr(m, 'phone'),
        phone2: mStr(m, 'phone2'),
        cnic: mStr(m, 'cnic'),
        address: mStr(m, 'address'),
        notes: mStr(m, 'notes'),
        roles: mStr(m, 'roles').split(',').where((e) => e.isNotEmpty).toSet(),
        propertyCount: mInt(m, 'property_count'),
        openRequirements: mInt(m, 'open_requirements'),
      );

  Map<String, Object?> toMap() => {
        'name': name.trim(),
        'father_name': fatherName.trim(),
        'phone': phone.trim(),
        'phone2': phone2.trim(),
        'cnic': cnic.trim(),
        'address': address.trim(),
        'notes': notes.trim(),
        'roles': roles.join(','),
      };
}

class Property {
  final String id, code, purpose, type, title, area, address, city, unit, features, mapUrl, status, notes, listedOn;
  final double size, marlaSqft, demand, minPrice;
  final int beds;
  final String? ownerId;
  final String ownerName, ownerPhone;
  final int photoCount;

  const Property({
    required this.id,
    this.code = '',
    this.purpose = 'sale',
    this.type = 'plot',
    this.title = '',
    this.area = '',
    this.address = '',
    this.city = '',
    this.size = 0,
    this.unit = 'marla',
    this.marlaSqft = 225,
    this.demand = 0,
    this.minPrice = 0,
    this.beds = 0,
    this.features = '',
    this.mapUrl = '',
    this.ownerId,
    this.status = 'available',
    this.notes = '',
    this.listedOn = '',
    this.ownerName = '',
    this.ownerPhone = '',
    this.photoCount = 0,
  });

  bool get isRent => purpose == 'rent';
  bool get isAvailable => status == 'available';
  String get sizeText => size <= 0 ? '' : LandSize.text(size, unit);

  /// "5 Marla House" / apna likha hua naam.
  String get heading => title.trim().isNotEmpty ? title.trim() : [sizeText, Labels.type(type)].where((e) => e.isNotEmpty).join(' ');
  /// WhatsApp ke liye hamesha English.
  String get headingEn => title.trim().isNotEmpty
      ? title.trim()
      : [if (size > 0) LandSize.text(size, unit, english: true), Labels.en(Labels.types, type)].join(' ');
  String get place => [area, city].where((e) => e.trim().isNotEmpty).join(', ');
  String get demandText => demand <= 0 ? Loc.t('Price on call', 'قیمت پوچھیں') : '${Fmt.price(demand)}${isRent ? Loc.t(' / month', ' ماہانہ') : ''}';

  factory Property.fromMap(Map<String, Object?> m) => Property(
        id: mStr(m, 'id'),
        code: mStr(m, 'code'),
        purpose: mStr(m, 'purpose') == 'rent' ? 'rent' : 'sale',
        type: mStr(m, 'type'),
        title: mStr(m, 'title'),
        area: mStr(m, 'area'),
        address: mStr(m, 'address'),
        city: mStr(m, 'city'),
        size: mDbl(m, 'size'),
        unit: mStr(m, 'unit').isEmpty ? 'marla' : mStr(m, 'unit'),
        marlaSqft: mDbl(m, 'marla_sqft') > 0 ? mDbl(m, 'marla_sqft') : 225,
        demand: mDbl(m, 'demand'),
        minPrice: mDbl(m, 'min_price'),
        beds: mInt(m, 'beds'),
        features: mStr(m, 'features'),
        mapUrl: mStr(m, 'map_url'),
        ownerId: mStrN(m, 'owner_id'),
        status: mStr(m, 'status').isEmpty ? 'available' : mStr(m, 'status'),
        notes: mStr(m, 'notes'),
        listedOn: mStr(m, 'listed_on'),
        ownerName: mStr(m, 'owner_name'),
        ownerPhone: mStr(m, 'owner_phone'),
        photoCount: mInt(m, 'photo_count'),
      );

  /// Haalat (status) yahan nahi — wo sirf saude / PropertyRepo.setStatus se badalti hai.
  Map<String, Object?> toMap() => {
        'purpose': purpose,
        'type': type,
        'title': title.trim(),
        'area': area.trim(),
        'address': address.trim(),
        'city': city.trim(),
        'size': size,
        'unit': unit,
        'marla_sqft': marlaSqft,
        'demand': demand,
        'min_price': minPrice,
        'beds': beds,
        'features': features.trim(),
        'map_url': mapUrl.trim(),
        'owner_id': ownerId,
        'notes': notes.trim(),
      };
}

/// Kisi client ki talab.
class Requirement {
  final String id, clientId, purpose, type, areas, unit, notes, followUp, status;
  final double sizeMin, sizeMax, marlaSqft, budgetMin, budgetMax;
  final int beds;
  final String clientName, clientPhone;

  const Requirement({
    required this.id,
    required this.clientId,
    this.purpose = 'sale',
    this.type = 'any',
    this.areas = '',
    this.sizeMin = 0,
    this.sizeMax = 0,
    this.unit = 'marla',
    this.marlaSqft = 225,
    this.budgetMin = 0,
    this.budgetMax = 0,
    this.beds = 0,
    this.notes = '',
    this.followUp = '',
    this.status = 'open',
    this.clientName = '',
    this.clientPhone = '',
  });

  bool get isOpen => status == 'open';

  List<String> get areaList => areas.split(RegExp(r'[,،\n]')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

  String get sizeText {
    if (sizeMin <= 0 && sizeMax <= 0) return '';
    if (sizeMin > 0 && sizeMax > 0 && sizeMin != sizeMax) return '${Fmt.area(sizeMin)}–${LandSize.text(sizeMax, unit)}';
    if (sizeMax <= 0) return '${LandSize.text(sizeMin, unit)}+';
    return LandSize.text(sizeMax, unit);
  }

  String get heading => [sizeText, Labels.type(type)].where((e) => e.isNotEmpty).join(type == 'any' ? ', ' : ' ');

  String get budgetText {
    if (budgetMax <= 0 && budgetMin <= 0) return Loc.t('Any budget', 'بجٹ کھلا');
    if (budgetMax <= 0) return '${Fmt.price(budgetMin)}+';
    if (budgetMin <= 0) return Loc.t('Up to ${Fmt.price(budgetMax)}', '${Fmt.price(budgetMax)} تک');
    return '${Fmt.price(budgetMin)} – ${Fmt.lakh(budgetMax)}';
  }

  factory Requirement.fromMap(Map<String, Object?> m) => Requirement(
        id: mStr(m, 'id'),
        clientId: mStr(m, 'client_id'),
        purpose: mStr(m, 'purpose') == 'rent' ? 'rent' : 'sale',
        type: mStr(m, 'type').isEmpty ? 'any' : mStr(m, 'type'),
        areas: mStr(m, 'areas'),
        sizeMin: mDbl(m, 'size_min'),
        sizeMax: mDbl(m, 'size_max'),
        unit: mStr(m, 'unit').isEmpty ? 'marla' : mStr(m, 'unit'),
        marlaSqft: mDbl(m, 'marla_sqft') > 0 ? mDbl(m, 'marla_sqft') : 225,
        budgetMin: mDbl(m, 'budget_min'),
        budgetMax: mDbl(m, 'budget_max'),
        beds: mInt(m, 'beds'),
        notes: mStr(m, 'notes'),
        followUp: mStr(m, 'follow_up'),
        status: mStr(m, 'status').isEmpty ? 'open' : mStr(m, 'status'),
        clientName: mStr(m, 'client_name'),
        clientPhone: mStr(m, 'client_phone'),
      );

  Map<String, Object?> toMap() => {
        'client_id': clientId,
        'purpose': purpose,
        'type': type,
        'areas': areaList.join(', '),
        'size_min': sizeMin,
        'size_max': sizeMax,
        'unit': unit,
        'marla_sqft': marlaSqft,
        'budget_min': budgetMin,
        'budget_max': budgetMax,
        'beds': beds,
        'notes': notes.trim(),
        'follow_up': followUp,
        'status': status,
      };
}

class Deal {
  final String id, code, purpose, propertyId, sellerId, buyerId, dealDate, transferDate, status, closedOn, cancelReason, notes;
  final String? requirementId, dealerId;
  final double price, security, commSeller, commBuyer, dealerShare;
  // joins
  final String sellerName, sellerPhone, buyerName, buyerPhone, dealerName;
  final Property property;

  /// Ab tak: khareedar se aaya, hamari commission mili (dono), sub-dealer ko diya, hamare paas amanat.
  final double paid, commSellerGot, commBuyerGot, dealerPaid, held;

  const Deal({
    required this.id,
    this.code = '',
    this.purpose = 'sale',
    required this.propertyId,
    required this.sellerId,
    required this.buyerId,
    this.requirementId,
    this.dealerId,
    required this.price,
    this.security = 0,
    required this.dealDate,
    this.transferDate = '',
    this.commSeller = 0,
    this.commBuyer = 0,
    this.dealerShare = 0,
    this.status = 'open',
    this.closedOn = '',
    this.cancelReason = '',
    this.notes = '',
    this.sellerName = '',
    this.sellerPhone = '',
    this.buyerName = '',
    this.buyerPhone = '',
    this.dealerName = '',
    this.property = const Property(id: ''),
    this.paid = 0,
    this.commSellerGot = 0,
    this.commBuyerGot = 0,
    this.dealerPaid = 0,
    this.held = 0,
  });

  bool get isRent => purpose == 'rent';
  bool get isOpen => status == 'open';
  bool get cancelled => status == 'cancelled';

  /// Khareedar ne malik ko kul kitna dena hai (kiraye mein: pehla mahina + security / advance).
  double get total => price + (isRent ? security : 0);
  double get balance => cancelled ? 0 : _pos(total - paid);
  double get commTotal => commSeller + commBuyer;
  double get commGot => commSellerGot + commBuyerGot;
  double get commSellerDue => cancelled ? 0 : _pos(commSeller - commSellerGot);
  double get commBuyerDue => cancelled ? 0 : _pos(commBuyer - commBuyerGot);
  double get commDue => commSellerDue + commBuyerDue;
  double get dealerDue => cancelled ? 0 : _pos(dealerShare - dealerPaid);

  static double _pos(double v) => v > 0.5 ? v : 0;

  factory Deal.fromMap(Map<String, Object?> m) => Deal(
        id: mStr(m, 'id'),
        code: mStr(m, 'code'),
        purpose: mStr(m, 'purpose') == 'rent' ? 'rent' : 'sale',
        propertyId: mStr(m, 'property_id'),
        sellerId: mStr(m, 'seller_id'),
        buyerId: mStr(m, 'buyer_id'),
        requirementId: mStrN(m, 'requirement_id'),
        dealerId: mStrN(m, 'dealer_id'),
        price: mDbl(m, 'price'),
        security: mDbl(m, 'security'),
        dealDate: mStr(m, 'deal_date'),
        transferDate: mStr(m, 'transfer_date'),
        commSeller: mDbl(m, 'comm_seller'),
        commBuyer: mDbl(m, 'comm_buyer'),
        dealerShare: mDbl(m, 'dealer_share'),
        status: mStr(m, 'status').isEmpty ? 'open' : mStr(m, 'status'),
        closedOn: mStr(m, 'closed_on'),
        cancelReason: mStr(m, 'cancel_reason'),
        notes: mStr(m, 'notes'),
        sellerName: mStr(m, 'seller_name'),
        sellerPhone: mStr(m, 'seller_phone'),
        buyerName: mStr(m, 'buyer_name'),
        buyerPhone: mStr(m, 'buyer_phone'),
        dealerName: mStr(m, 'dealer_name'),
        property: Property(
          id: mStr(m, 'property_id'),
          code: mStr(m, 'p_code'),
          purpose: mStr(m, 'purpose'),
          type: mStr(m, 'p_type'),
          title: mStr(m, 'p_title'),
          area: mStr(m, 'p_area'),
          address: mStr(m, 'p_address'),
          city: mStr(m, 'p_city'),
          size: mDbl(m, 'p_size'),
          unit: mStr(m, 'p_unit').isEmpty ? 'marla' : mStr(m, 'p_unit'),
          marlaSqft: mDbl(m, 'p_marla'),
          photoCount: mInt(m, 'p_photos'),
        ),
        paid: mDbl(m, 'paid'),
        commSellerGot: mDbl(m, 'comm_seller_got'),
        commBuyerGot: mDbl(m, 'comm_buyer_got'),
        dealerPaid: mDbl(m, 'dealer_paid'),
        held: mDbl(m, 'held_amount'),
      );
}

/// side: price / comm_seller / comm_buyer / dealer. Commission ki wapsi manfi raqam hai.
class DealPayment {
  final String id, dealId, side, label, method, paidOn, receiptNo, held, handedOn, note, receivedBy, status, voidReason;
  final double amount;
  final String dealCode, buyerName, sellerName;

  const DealPayment({
    required this.id,
    required this.dealId,
    this.side = 'price',
    this.label = '',
    required this.amount,
    this.method = 'Cash',
    required this.paidOn,
    this.receiptNo = '',
    this.held = '',
    this.handedOn = '',
    this.note = '',
    this.receivedBy = '',
    this.status = 'active',
    this.voidReason = '',
    this.dealCode = '',
    this.buyerName = '',
    this.sellerName = '',
  });

  bool get isVoid => status == 'void';
  bool get isRefund => amount < 0;
  bool get isPrice => side == 'price';

  factory DealPayment.fromMap(Map<String, Object?> m) => DealPayment(
        id: mStr(m, 'id'),
        dealId: mStr(m, 'deal_id'),
        side: mStr(m, 'side').isEmpty ? 'price' : mStr(m, 'side'),
        label: mStr(m, 'label'),
        amount: mDbl(m, 'amount'),
        method: mStr(m, 'method').isEmpty ? 'Cash' : mStr(m, 'method'),
        paidOn: mStr(m, 'paid_on'),
        receiptNo: mStr(m, 'receipt_no'),
        held: mStr(m, 'held'),
        handedOn: mStr(m, 'handed_on'),
        note: mStr(m, 'note'),
        receivedBy: mStr(m, 'received_by'),
        status: mStr(m, 'status').isEmpty ? 'active' : mStr(m, 'status'),
        voidReason: mStr(m, 'void_reason'),
        dealCode: mStr(m, 'deal_code'),
        buyerName: mStr(m, 'buyer_name'),
        sellerName: mStr(m, 'seller_name'),
      );
}
