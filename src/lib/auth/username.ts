/** Mirrors public.username_problem() in the database. The database is the real enforcer. */
export const USERNAME_PATTERN = /^[A-Za-z][A-Za-z0-9_]{2,19}$/;
export const USERNAME_HELP = "3–20 characters: letters, numbers and underscores, starting with a letter.";
export const MIN_PASSWORD_LENGTH = 8;

export function validateUsername(value: string): string | null {
  return USERNAME_PATTERN.test(value) ? null : `Username must be ${USERNAME_HELP}`;
}
