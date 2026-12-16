import assert from 'node:assert/strict';
import test from 'node:test';
import { createTransportCatalog } from '../lib/transport-catalog.mjs';

class ApiError extends Error {
  constructor(status, code) {
    super(code);
    this.status = status;
  }
}

test('staff can register passenger and cargo operators; customers see separate catalogs', async (t) => {
  const old = process.env.EFATA_TRANSPORT_PILOT_HOLDS;
  delete process.env.EFATA_TRANSPORT_PILOT_HOLDS;
  t.after(() => {
    if (old === undefined) delete process.env.EFATA_TRANSPORT_PILOT_HOLDS;
    else process.env.EFATA_TRANSPORT_PILOT_HOLDS = old;
  });
  const parks = [];
  const queries = [];
  const pool = {
    async query(sql, params) {
      queries.push(sql);
      if (sql.includes('insert into efata.transport_operators')) {
        const [operatorName, affiliation, service, name, address, stateCode, lat, lng] = params;
        const park = { id: String(parks.length + 1), operatorName, affiliation, service,
          name, address, stateCode, lat, lng };
        parks.push(park);
        return { rows: [{ id: park.id }] };
      }
      if (sql.includes('from efata.transport_departures')) {
        assert.doesNotMatch(sql, /transport_holds/);
        return { rows: [{ parkId: params[0][0], destination: 'Lokoja', availableSeats: 12 }] };
      }
      return { rows: params
        ? parks.filter((p) => p.stateCode === params[0] && p.service === params[1])
        : parks };
    },
  };
  const catalog = createTransportCatalog({
    pool, ApiError, account: async (role) => ({ id: role, role, accountStatus: 'active' }),
  });
  for (const service of ['passenger', 'cargo']) {
    const park = { action: 'register-park', operatorName: 'Demo ' + service,
      name: 'Test terminal', address: 'Test fixture', affiliation: 'Independent',
      service, lat: 9.0765, lng: 7.3986 };
    await assert.rejects(catalog.writeTransport('customer', park), /admin_access_required/);
    await catalog.writeTransport('admin', park);
  }
  const manage = new URLSearchParams('manage=1');
  await assert.rejects(catalog.readTransport('customer', manage), /admin_access_required/);
  assert.equal((await catalog.readTransport('admin', manage)).parks.length, 2);
  const passenger = await catalog.readTransport('customer',
    new URLSearchParams('transport=passenger&state=NG-FC'));
  assert.equal(passenger.holdsEnabled, false);
  assert.equal(passenger.parks.length, 1);
  assert.equal(passenger.parks[0].operatorName, 'Demo passenger');
  assert.equal(passenger.parks[0].departures[0].destination, 'Lokoja');
  const beforeCargo = queries.length;
  const cargo = await catalog.readTransport('customer',
    new URLSearchParams('transport=cargo&state=NG-FC'));
  assert.equal(cargo.parks.length, 1);
  assert.equal(cargo.parks[0].operatorName, 'Demo cargo');
  assert.deepEqual(cargo.parks[0].departures, []);
  assert.equal(queries.length - beforeCargo, 1);
});
