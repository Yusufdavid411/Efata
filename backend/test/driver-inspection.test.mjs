import assert from 'node:assert/strict';
import test from 'node:test';
import {
  inspectionChecks, inspectionPhotos, parseDriverInspection, parseInspectionReview,
} from '../lib/driver-inspection.mjs';

const photoBase = 'https://res.cloudinary.com/dk21bi5fg/image/upload/test';
const application = {
  vin: ' 1hgbh41jxmN109186 ', make: ' Test ', model: 'Vehicle',
  year: 2024, registrationExpires: '2099-12-31', roadworthinessExpires: '2099-12-31',
  odometer: 1230, odometerUnit: 'km', acknowledged: true,
  photos: Object.fromEntries(inspectionPhotos.map(angle => [angle, `${photoBase}/${angle}.jpg`])),
};

test('driver inspection normalizes evidence and discards caller-supplied approval', () => {
  const parsed = parseDriverInspection({ ...application, passed: true, reviewerId: 'caller' });
  assert.equal(parsed.vin, '1HGBH41JXMN109186');
  assert.equal(parsed.make, 'Test');
  assert.equal(Object.hasOwn(parsed, 'passed'), false);
  assert.equal(Object.hasOwn(parsed, 'reviewerId'), false);
});

test('driver inspection requires current documents, acknowledgement and distinct valid photos', () => {
  for (const invalid of [
    { registrationExpires: '2000-01-01' },
    { roadworthinessExpires: '2099-02-30' },
    { acknowledged: false },
    { photos: { ...application.photos, rear: application.photos.front } },
    { photos: { ...application.photos, rear: 'https://example.org/rear.jpg' } },
  ]) {
    assert.equal(parseDriverInspection({ ...application, ...invalid }), null);
  }
});

test('staff review preserves failures and requires a result for every check', () => {
  const checks = Object.fromEntries(inspectionChecks.map(key => [key, true]));
  assert.deepEqual(parseInspectionReview({ ...checks, roadTest: false }), { ...checks, roadTest: false });
  assert.equal(parseInspectionReview({ ...checks, roadTest: 'pass' }), null);
});

test('motorcycles use exterior evidence while cabin vehicles require a separate cabin photo', () => {
  const photos = { ...application.photos };
  delete photos.cab;
  const submission = { ...application, photos, exteriorColour: ' Grey ', seatingCapacity: 2 };
  const motorcycle = parseDriverInspection(submission, 'Motorcycle');
  assert.equal(motorcycle.exteriorColour, 'Grey');
  assert.deepEqual(Object.keys(motorcycle.photos), ['front', 'rear', 'left', 'right']);
  assert.equal(parseDriverInspection(submission, 'Van'), null);
  assert.equal(parseDriverInspection({ ...submission, seatingCapacity: -1 }, 'Motorcycle'), null);
});


test('vehicle inspection completeness is independent of driver name and phone', async () => {
  const { hasVehicleDocuments } = await import('../lib/driver-inspection.mjs');
  const saved = {vehicleType:'Car', plateNumber:'ABC123', licenseUrl:'saved', vehiclePhotoUrl:'photo'};
  assert.equal(hasVehicleDocuments(saved, {}), true);
  assert.equal(hasVehicleDocuments({...saved, licenseUrl:null}, {}), false);
});
test('approved vehicle evidence stays locked until Admin reopens verification', async () => {
  const { approvedVehicleChanged } = await import('../lib/driver-inspection.mjs');
  const saved = {verificationStatus:'approved',vehicleType:'Car',inspectionSubmission:{make:'Toyota'}};
  assert.equal(approvedVehicleChanged(saved, {vehicleType:'Car',inspection:{make:'Toyota'}}), false);
  assert.equal(approvedVehicleChanged(saved, {vehicleType:'Motorcycle'}), true);
  assert.equal(approvedVehicleChanged(saved, {inspection:{make:'Honda'}}), true);
  assert.equal(approvedVehicleChanged({...saved,verificationStatus:'incomplete'}, {vehicleType:'Motorcycle'}), false);
});
