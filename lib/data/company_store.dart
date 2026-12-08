import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/pricing.dart';
import '../printing/logo_raster.dart';

class CompanyStore {
  static const key = 'company_profile';

  Future<CompanyInfo?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map) return null;
      final logo = _text(json['logo']);
      return CompanyInfo(
        name: _text(json['name']),
        legalName: _text(json['legal_name']),
        address: _text(json['address']),
        city: _text(json['city']),
        phone: _text(json['phone']),
        email: _text(json['email']),
        website: _text(json['website']),
        vatRegistered: json['vat_registered'] == true,
        vatPricing: json['vat_pricing'] == 'inclusive' ? VatPricing.inclusive : VatPricing.exclusive,
        vatNumber: _text(json['vat_number']),
        brn: _text(json['brn']),
        tan: _text(json['tan']),
        logoSource: logo,
        logoBytes: logoRaster(logo),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> save(CompanyInfo company) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      key,
      jsonEncode({
        'name': company.name,
        'legal_name': company.legalName,
        'address': company.address,
        'city': company.city,
        'phone': company.phone,
        'email': company.email,
        'website': company.website,
        'vat_registered': company.vatRegistered,
        'vat_pricing': company.vatPricing == VatPricing.inclusive ? 'inclusive' : 'exclusive',
        'vat_number': company.vatNumber,
        'brn': company.brn,
        'tan': company.tan,
        'logo': company.logoSource,
      }),
    );
  }

  String _text(Object? value) => value is String ? value : '';
}
