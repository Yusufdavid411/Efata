import {readFileSync} from 'node:fs';
export default function live(req, res) {
  res.setHeader('Cache-Control', 'no-store');
  res.setHeader('Content-Type', 'application/json; charset=utf-8');
  if (req.method !== 'GET') {
    res.setHeader('Allow', 'GET');
    res.statusCode = 405;
    return res.end(JSON.stringify({ error: 'method_not_allowed' }));
  }
  if(new URL(req.url,'http://localhost').searchParams.get('config')==='brand') {
    res.setHeader('Access-Control-Allow-Origin','*');
    res.statusCode=200; return res.end(readFileSync(new URL('../assets/brand.json',import.meta.url)));
  }
  if(new URL(req.url,'http://localhost').searchParams.get('asset')==='logo') {
    res.setHeader('Content-Type','image/png'); res.setHeader('Cache-Control','public,max-age=86400');
    res.statusCode=200; return res.end(readFileSync(new URL('../assets/efata-mark.png',import.meta.url)));
  }
  res.statusCode = 200;
  return res.end(JSON.stringify({ service: 'efata-backend', status: 'live' }));
}
