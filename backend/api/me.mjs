import { parseDriverInspection } from '../lib/driver-inspection.mjs';
import { allowedOrigins, authenticate, bearerToken, handleOptions, prepareApi, readJson, sendJson } from '../lib/api-http.mjs';
import { createRuntime } from '../lib/runtime.mjs';

export function createMeHandler({ verify, getMe, readNotifications, markNotificationsRead, updatePreferences, updateProfile, requestEmailChange, syncCustomerEmail, isEmailAvailable, origins = allowedOrigins() } = {}) {
  return async function me(req, res) {
    if (handleOptions(req, res, ['GET', 'PATCH'], origins)) return;
    if (!prepareApi(req, res, origins)) return sendJson(res, 403, { error: 'origin_not_allowed' });
    if (!['GET', 'PATCH'].includes(req.method)) {
      res.setHeader('Allow', 'GET, PATCH, OPTIONS');
      return sendJson(res, 405, { error: 'method_not_allowed' });
    }
    if (!verify || !getMe) return sendJson(res, 503, { error: 'api_not_configured' });
    try {
      const identity = await authenticate(req, verify);
      if (!identity?.uid) return sendJson(res, 401, { error: 'session_invalid' });
      if (req.method === 'GET' && new URL(req.url,'http://localhost').searchParams.get('notifications')==='1') {
        if(!readNotifications)return sendJson(res,503,{error:'api_not_configured'});
        return sendJson(res,200,await readNotifications(identity.uid));
      }
      if (req.method === 'PATCH') {
        const body = await readJson(req, 16 * 1024);
        if (Object.hasOwn(body??{},'notificationsReadBefore')) {
          if(!markNotificationsRead || Object.keys(body).length!==1)return sendJson(res,400,{error:'invalid_request'});
          return sendJson(res,200,await markNotificationsRead(identity.uid,body.notificationsReadBefore));
        }
        if (Object.hasOwn(body ?? {}, 'preferences')) {
          const values = body.preferences;
          if (Object.keys(body).length !== 1 || !values || typeof values !== 'object' ||
              Array.isArray(values) || !Object.keys(values).length ||
              Object.entries(values).some(([key, value]) =>
                !['mapBackground', 'orderNotificationsEnabled'].includes(key) || typeof value !== 'boolean')) {
            return sendJson(res, 400, { error: 'invalid_preferences' });
          }
          if (!updatePreferences) return sendJson(res, 503, { error: 'api_not_configured' });
          const preferences = await updatePreferences(identity.uid, values);
          return sendJson(res, 200, { preferences });
        }
        if (body && typeof body === 'object' && Object.hasOwn(body, 'email')) {
          const email = typeof body.email === 'string' ? body.email.trim().toLowerCase() : '';
          if (Object.keys(body).length !== 1 || email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
            return sendJson(res, 400, { error: 'invalid_email' });
          }
          if (!requestEmailChange) return sendJson(res, 503, { error: 'api_not_configured' });
          const account = await getMe(identity.uid);
          if (!['customer', 'driver'].includes(account?.role)) return sendJson(res, 403, { error: 'account_unavailable' });
          if (email === (identity.verifiedAuthEmail || account.email).toLowerCase()) {
            return sendJson(res, 400, { error: 'email_unchanged' });
          }
          if (isEmailAvailable && !await isEmailAvailable(identity.uid, email)) {
            return sendJson(res, 409, { error: 'email_unavailable' });
          }
          await requestEmailChange(bearerToken(req), email);
          return sendJson(res, 202, { confirmationRequired: true });
        }
        if (!updateProfile) return sendJson(res, 503, { error: 'api_not_configured' });
        const inspection = Object.hasOwn(body ?? {}, 'inspection') ? parseDriverInspection(body.inspection, body.vehicleType) : undefined;
        if (inspection === null) return sendJson(res, 400, { error: 'invalid_driver_inspection' });
        const fields = { name: 120, phone: 40, operatingCountry: 2, operatingRegion: 100, address: 500, vehicleType: 80, plateNumber: 40, licenseUrl: 1000, photoUrl: 1000, vehiclePhotoUrl: 1000 };
        if (!body || Array.isArray(body) || typeof body !== 'object' ||
            !Object.keys(body).length || Object.entries(body).some(([key, value]) =>
              key !== 'inspection' && (!Object.hasOwn(fields, key) || typeof value !== 'string' ||
              !value.trim() || value.length > fields[key]))) {
          return sendJson(res, 400, { error: 'invalid_profile' });
        }
        for (const key of ['licenseUrl', 'photoUrl', 'vehiclePhotoUrl']) {
          if (body[key] && !/^https:\/\/res\.cloudinary\.com\/dk21bi5fg\/image\/upload\//.test(body[key])) {
            return sendJson(res, 400, { error: 'invalid_profile_asset' });
          }
        }
        return sendJson(res, 200, { account: await updateProfile(identity.uid, inspection ? { ...body, inspection } : body) });
      }
      let account = await getMe(identity.uid);
      if (!account) return sendJson(res, 404, { error: 'account_not_found' });
      if (['customer', 'driver'].includes(account.role) && syncCustomerEmail && identity.verifiedAuthEmail &&
          (account.email !== identity.verifiedAuthEmail || !account.emailVerified)) {
        account = await syncCustomerEmail(identity.uid, identity.verifiedAuthEmail);
      }
      return sendJson(res, 200, { account });
    } catch (error) {
      return sendJson(res, error.statusCode ?? 503, { error: error.statusCode ? error.code ?? error.message : 'service_unavailable' });
    }
  };
}

const runtime = createRuntime();
export default createMeHandler(runtime ? {
  verify: runtime.verify,
  getMe: runtime.repository.getMe,
  readNotifications: runtime.repository.readNotifications,
  markNotificationsRead: runtime.repository.markNotificationsRead,
  updatePreferences: runtime.repository.updatePreferences,
  updateProfile: runtime.repository.updateProfile,
  requestEmailChange: runtime.requestEmailChange,
  syncCustomerEmail: runtime.repository.syncCustomerEmail,
  isEmailAvailable: runtime.repository.isEmailAvailable,
} : undefined);
