# draw-manager

কমিটি (ROSCA) চালানোর অ্যাপ: কিস্তির হিসাব, ড্রয়ের তারিখ আর চাকা ঘুরিয়ে ড্র।

- Design: [docs/superpowers/specs/2026-12-09-draw-manager-design.md](docs/superpowers/specs/2026-12-09-draw-manager-design.md)
- Plan ১ (backend): [docs/superpowers/plans/2026-12-09-draw-manager-1-backend.md](docs/superpowers/plans/2026-12-09-draw-manager-1-backend.md)
- Mobile app (Flutter, Android): [apps/mobile](apps/mobile/README.md): run, build আর UI নিয়ম

## Development

```
scripts/db-migrate.sh            # pending migration apply করা
scripts/db-migrate.sh --status   # applied / pending দেখা
scripts/db-test.sh               # supabase/tests/[0-9]*.sql চালানো (প্রতিটা rollback হয়)
```

`.env` লাগবে (`.env.example` দেখো)।
