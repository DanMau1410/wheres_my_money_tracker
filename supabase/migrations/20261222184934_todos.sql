CREATE TABLE "public"."todos" (
  "id"         uuid                     NOT NULL DEFAULT gen_random_uuid(),
  "title"      text                     NOT NULL,
  "created_at" timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT "todos_pkey" PRIMARY KEY (id),
  "user_id"    uuid                     NOT NULL DEFAULT auth.uid()
);

ALTER TABLE "public"."todos"
  ENABLE ROW LEVEL SECURITY;

GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE "public"."todos" TO "authenticated";
REVOKE ALL ON TABLE "public"."todos" FROM "anon";

REVOKE ALL ON TABLE "public"."todos" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."todos" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."todos" TO "service_role";

ALTER TABLE "public"."todos"
  ADD CONSTRAINT "todos_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

CREATE POLICY "todos_insert_own" ON "public"."todos"
  FOR INSERT
  TO "authenticated"
  WITH CHECK ((user_id = (select auth.uid())));

CREATE POLICY "todos_select_own" ON "public"."todos"
  FOR SELECT
  TO "authenticated"
  USING ((user_id = (select auth.uid())));
