-- Run this once AFTER 000_full_schema.sql to make alvo4breezy@gmail.com the
-- founding administrator. Safe to re-run.
INSERT INTO public.profiles (id, full_name, email)
VALUES ('d1be6539-c494-4978-b93a-2fe8c61388d3', 'ApexCare Admin', 'alvo4breezy@gmail.com')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.user_roles (user_id, role)
VALUES ('d1be6539-c494-4978-b93a-2fe8c61388d3', 'admin')
ON CONFLICT (user_id, role) DO NOTHING;
