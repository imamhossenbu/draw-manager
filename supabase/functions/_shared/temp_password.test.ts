// Run with: node --test supabase/functions/_shared/temp_password.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { tempPassword } from "./temp_password.ts";

test("tempPassword is 8 chars from the allowed alphabet", () => {
  for (let i = 0; i < 200; i++) {
    assert.match(tempPassword(), /^[A-HJKMNP-Z2-9]{8}$/);
  }
});
