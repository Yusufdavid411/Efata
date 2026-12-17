const topics = new Set(['General inquiry', 'Rides', 'Send', 'Travel', 'Commercial haulage']);
const bounded = (value, max) => typeof value === 'string' && value.length <= max && Boolean(value.trim());

export function isContactMessage(data) {
  return data &&
    typeof data.id === 'string' && /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(data.id) &&
    bounded(data.name, 100) && bounded(data.email, 254) &&
    /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(data.email.trim()) &&
    topics.has(data.topic) && bounded(data.message, 1500);
}
