import { isDeepStrictEqual } from 'node:util';
const vinPattern = /^[A-HJ-NPR-Z0-9]{17}$/;
export const inspectionPhotos = ['front', 'rear', 'left', 'right', 'cab'];
const photoPattern = /^https:\/\/res\.cloudinary\.com\/dk21bi5fg\/image\/upload\/[\w./-]+$/;

export function parseDriverInspection(input, vehicleType) {
  if (!input || typeof input !== 'object' || Array.isArray(input)) return null;
  const requiredPhotos = vehicleType === 'Motorcycle' ? inspectionPhotos.slice(0, 4) : inspectionPhotos;
  const { vin, make, model, year, registrationExpires, roadworthinessExpires,
    odometer, odometerUnit, photos, acknowledged, exteriorColour, interiorColour, ownerName,
    seatingCapacity, loadCapacityKg } = input;
  if (typeof vin !== 'string' || !vinPattern.test(vin.trim().toUpperCase()) ||
      ![make, model].every(value => typeof value === 'string' && value.trim() && value.length <= 80) ||
      !Number.isInteger(year) || year < 1900 || year > new Date().getUTCFullYear() + 1 ||
      !validExpiry(registrationExpires) || !validExpiry(roadworthinessExpires) ||
      !Number.isSafeInteger(odometer) || odometer < 0 || !['km', 'mi'].includes(odometerUnit) ||
      acknowledged !== true || !photos || typeof photos !== 'object' ||
      !requiredPhotos.every(key => typeof photos[key] === 'string' && photos[key].length <= 1000 &&
        photoPattern.test(photos[key])) ||
      new Set(requiredPhotos.map(key => photos[key])).size !== requiredPhotos.length) return null;
  const optionalText = { exteriorColour, interiorColour, ownerName };
  if (Object.values(optionalText).some(value => value !== undefined &&
    (typeof value !== 'string' || !value.trim() || value.length > 80)) ||
    [[seatingCapacity, 100], [loadCapacityKg, 200000]].some(([value, max]) =>
      value !== undefined && (!Number.isInteger(value) || value < 1 || value > max))) return null;
  return {
    ...Object.fromEntries(Object.entries(optionalText)
      .filter(([, value]) => value !== undefined).map(([key, value]) => [key, value.trim()])),
    ...(seatingCapacity !== undefined && { seatingCapacity }),
    ...(loadCapacityKg !== undefined && { loadCapacityKg }),
    vin: vin.trim().toUpperCase(), make: make.trim(), model: model.trim(), year,
    registrationExpires, roadworthinessExpires, odometer, odometerUnit,
    photos: Object.fromEntries(requiredPhotos.map(key => [key, photos[key]])), acknowledged,
  };
}

export function validExpiry(value) {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
  const parsed = new Date(value);
  return !Number.isNaN(parsed.valueOf()) && parsed.toISOString().slice(0, 10) === value &&
    value >= new Date().toISOString().slice(0, 10);
}

export const inspectionChecks = [
  'driverLicence', 'documents', 'bodyAndGlass', 'cabAndSafetyEquipment', 'lightsAndIndicators',
  'engineAndFluids', 'brakesAndSteering', 'tyresAndSuspension', 'roadTest',
];

export function parseInspectionReview(input) {
  if (!input || typeof input !== 'object' || Array.isArray(input) ||
      !inspectionChecks.every(key => typeof input[key] === 'boolean')) return null;
  return Object.fromEntries(inspectionChecks.map(key => [key, input[key]]));
}

// Inspection saving is independent of personal/contact profile completion.
export function hasVehicleDocuments(previous = {}, changes = {}) {
  return ['vehicleType', 'plateNumber', 'licenseUrl', 'vehiclePhotoUrl']
    .every(key => Boolean((changes[key] ?? previous[key])?.trim()));
}

export function approvedVehicleChanged(previous = {}, changes = {}) {
  if (previous.verificationStatus !== 'approved') return false;
  return ['vehicleType', 'plateNumber', 'licenseUrl', 'vehiclePhotoUrl']
    .some(key => changes[key] !== undefined && changes[key] !== previous[key]) ||
    (changes.inspection !== undefined &&
      !isDeepStrictEqual(changes.inspection, previous.inspectionSubmission));
}
