import 'package:flutter_test/flutter_test.dart';
import 'package:garaj/core/domain/domain.dart';

void main() {
  const shell = Station(id: 'shell', name: 'Shell Karşıyaka');
  const izmir = Station(id: 'izmir', name: 'İzmir Opet');
  const bornova = Station(id: 'bornova', name: 'Opet Bornova');
  const stations = [shell, izmir, bornova];

  List<String> named(String name, [List<Station> from = stations]) =>
      DomainRules.stationsNamed(from, name).map((s) => s.id).toList();

  test('a blank name names no station', () {
    expect(named(''), isEmpty);
    expect(named('   '), isEmpty);
  });

  test('spaces around and between words do not matter', () {
    expect(named('  Shell   Karşıyaka '), ['shell']);
  });

  test('Turkish case and letters do not matter', () {
    expect(named('SHELL KARŞIYAKA'), ['shell']);
    expect(named('shell karsiyaka'), ['shell']);
    expect(named('izmir opet'), ['izmir']);
    expect(named('İZMİR OPET'), ['izmir']);
  });

  test('part of a name is a different name', () {
    expect(named('Shell'), isEmpty);
    expect(named('Opet'), isEmpty);
  });

  test('branches sharing a name are all returned, none is preferred', () {
    const twin = Station(id: 'twin', name: 'opet  bornova');
    expect(named('Opet Bornova', [...stations, twin]), ['bornova', 'twin']);
  });
}
