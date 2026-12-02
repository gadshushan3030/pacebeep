import { Pool, types } from "pg";

// DATE columns stay "YYYY-MM-DD" strings instead of local-midnight Date objects.
types.setTypeParser(1082, (v) => v);
// TIME columns as "HH:MM", the shape the API takes, instead of "18:00:00".
types.setTypeParser(1083, (v) => v.slice(0, 5));

const g = globalThis as { pgPool?: Pool };
export const pool = (g.pgPool ??= new Pool({ connectionString: process.env.DATABASE_URL, max: 5 }));

export async function sql<T = Record<string, unknown>>(text: string, params: unknown[] = []) {
  return (await pool.query(text, params)).rows as T[];
}

const DEFAULT_TIMEZONE = "Asia/Jerusalem";

// Configured IANA timezone for "today" boundaries and run date formatting.
// Falls back to Asia/Jerusalem when unset or invalid so the hosted demo keeps working.
export function appTimezone(): string {
  const configured = (process.env.APP_TIMEZONE || process.env.USER_TIMEZONE || "").trim();
  if (!configured) return DEFAULT_TIMEZONE;
  try {
    new Intl.DateTimeFormat("en-CA", { timeZone: configured });
    return configured;
  } catch {
    return DEFAULT_TIMEZONE;
  }
}

// Local date (YYYY-MM-DD) in appTimezone(), now or at `at`; the server runs in UTC on Vercel.
export function today(at = new Date()) {
  return new Intl.DateTimeFormat("en-CA", { timeZone: appTimezone() }).format(at);
}
