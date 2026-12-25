import 'package:flutter_test/flutter_test.dart';
import 'package:upsc_wars/features/community/domain/qotd_catalog_meta.dart';

void main() {
  test('static questions keep subject and topic display names', () {
    expect(
      qotdCatalogMetaLine(
        subject: 'Economy',
        topic: 'Agriculture',
        gsSubject: 'Economy',
        sourceKind: 'static',
        language: 'en',
      ),
      'Subject · Economy   Topic · Agriculture',
    );
  });

  test('PYQ year-pack slug uses the GS subject and year', () {
    expect(
      qotdCatalogMetaLine(
        subject: 'upsc_pyq_2024',
        topic: 'Geography',
        gsSubject: 'Geography',
        sourceKind: 'pyq',
        sourceYear: 2024,
        language: 'en',
      ),
      'Subject · Geography   Prelims PYQ · 2024',
    );
  });

  test('PYQ with placeholder subject hides default topic', () {
    expect(
      qotdCatalogMetaLine(
        subject: 'upsc_pyq_2025',
        topic: 'default',
        gsSubject: 'default',
        sourceKind: 'pyq',
        sourceYear: 2025,
        language: 'en',
      ),
      'Subject · Prelims PYQ · 2025',
    );
  });

  test('PYQ pipeline labels map to app subject names', () {
    expect(
      qotdCatalogMetaLine(
        subject: 'upsc_pyq_2023',
        topic: 'Indian Polity & Governance',
        gsSubject: 'Indian Polity & Governance',
        sourceKind: 'pyq',
        sourceYear: 2023,
        language: 'en',
      ),
      'Subject · Polity   Prelims PYQ · 2023',
    );
  });
}
