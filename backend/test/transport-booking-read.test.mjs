import assert from 'node:assert/strict';
import test from 'node:test';
import { createTransportBookingRead } from '../lib/transport-booking-read.mjs';

class ApiError extends Error {
  constructor(statusCode, code) {
    super(code);
    this.statusCode = statusCode;
    this.code = code;
  }
}

const fixture = {
  reference: 'efata-00000000000000000000000000000001',
  departureId: '12345678-1234-4234-8234-123456789012',
  seats: 2,
  totalKobo: '1700000',
  currency: 'NGN',
  status: 'scheduled',
  active: true,
  companyName: 'Demo Passenger Company',
  parkName: 'Demo Park',
  parkAddress: 'Abuja',
  parkLat: 9.0579,
  parkLng: 7.4951,
  destination: 'Lokoja',
  vehicle: 'Demo Bus',
  boardingAt: new Date('2028-07-09T09:00:00+01:00'),
  departureAt: new Date('2028-07-09T09:30:00+01:00'),
  verifiedAt: new Date('2028-07-08T16:00:00+01:00'),
};

test('only the signed-in customer can ask for their own trip list', async () => {
  const pool = { query: () => assert.fail('non-customer should not query itinerary') };
  const account = async (role) => ({ role, accountStatus: role === 'inactive' ? 'suspended' : 'active' });
  const { readTransportBookings } = createTransportBookingRead({ pool, account, ApiError });
  for (const role of ['admin', 'driver', 'inactive']) {
    await assert.rejects(readTransportBookings(role), { statusCode: 403, code: 'transport_access_required' });
  }
});

test('itinerary filters on verified tickets and returns stable ISO times and exact park coordinates', async () => {
  const { readTransportBookings } = createTransportBookingRead({
    pool: {
      query: async (sql, args) => {
        assert.match(sql, /t\.customer_id=\$1 and t\.status='confirmed' and t\.verified_at is not null/);
        assert.match(sql, /d\.status='scheduled' and d\.departure_at <= now\(\)/);
        assert.match(sql, /d\.status='departed' and d\.departure_at <= now\(\) - interval '48 hours'/);
        assert.match(sql, /status in \('scheduled','departed'\) as active/);
        assert.match(sql, /\$2='history' and not active/);
        assert.deepEqual(args, ['active-customer', 'history', 26, 25]);
        return { rows: Array.from({ length: 26 }, () => ({
          ...fixture, status: 'completed', active: false,
        })) };
      },
    },
    account: async () => ({ id: 'active-customer', role: 'customer', accountStatus: 'active' }),
    ApiError,
  });

  const result = await readTransportBookings('subject', new URLSearchParams('scope=history&page=2'));
  assert.equal(result.nextPage, 3);
  assert.equal(result.bookings.length, 25);
  assert.deepEqual(result.bookings[0], {
    ...fixture,
    status: 'completed',
    active: false,
    boardingAt: '2028-07-09T08:00:00.000Z',
    departureAt: '2028-07-09T08:30:00.000Z',
    verifiedAt: '2028-07-08T15:00:00.000Z',
  });
});

test('invalid itinerary scopes or pages are rejected without querying bookings', async () => {
  const { readTransportBookings } = createTransportBookingRead({
    pool: { query: () => assert.fail('invalid query should not read itinerary') },
    account: async () => ({ id: 'customer', role: 'customer', accountStatus: 'active' }),
    ApiError,
  });
  for (const query of ['scope=operator', 'page=-1', 'page=1.5', 'page=101', 'page=']) {
    await assert.rejects(readTransportBookings('subject', new URLSearchParams(query)), {
      statusCode: 400,
      code: 'invalid_transport_bookings_query',
    });
  }
});
