# Sign-in and the admin screens (Group 4)

The Vue app's first real screens: sign in, a dashboard, and the screens a firm's
administrators use to manage users, roles and the firm itself.

## 1. Endpoints added

| Method and path | Permission | Notes |
| --- | --- | --- |
| `GET /api/v1/roles`, `GET /roles/:id` | `roles.view` | Each role with `permissions` (slugs), `userCount` and `protected` |
| `POST /api/v1/roles` | `roles.create` | `{ name, description?, permissions? }` |
| `PATCH /api/v1/roles/:id` | `roles.update` | `permissions` replaces the whole set |
| `DELETE /api/v1/roles/:id` | `roles.delete` | 204; assignments go with it |
| `GET /api/v1/permissions` | `roles.view` | The catalogue, each with a `group` (`users.create` is in `users`) |
| `GET /api/v1/firm` | `firm.view` | The host's firm and its domains. Singular: no id |
| `PATCH /api/v1/firm` | `firm.update` | `{ name?, timezone?, locale? }` only |

`/api/v1/users` now returns each user's `roles`, and accepts `roleIds` on create
and update (the exact set) and `password` on update (a reset).

`ApiRouteRegistry.resource()` gained `singular = true` for a thing there is one
of per firm: `GET`/`PATCH`/`PUT` on the bare name, no `:id`.

## 2. Rules that stop a firm locking itself out

- **The owner role is protected.** It cannot be deleted (409) and its
  permissions cannot be edited (422). It always holds everything, kept current by
  `RoleService.seedDefaultRolesForFirm` as modules add permissions.
- **A firm always keeps one active owner.** Removing the owner role from, or
  deactivating, the last active owner is refused with `Auth.InvalidLastOwner`
  (422), whether through the API or a service call.
- **You cannot deactivate your own account** through the API (422).
- **Writes are all-or-nothing.** A user create or update, and a role create or
  update, run in one transaction, so a bad role id or permission slug leaves
  nothing half-written. A weak password is checked before anything is written.
- **A role of another firm is refused like one that does not exist**
  (`Auth.InvalidRoleSelection`, 422), so role ids cannot be probed.
- Firm status and slug are not editable from the firm's own screen.

## 3. The Vue side

- `src/stores/auth.ts`: the token lives in `sessionStorage` (it dies with the
  tab), with the user, permissions and firm from `/auth/me`.
  `connectSession()` hands the client the token and a callback for a session
  that expires while in use.
- `src/api/client.ts` sends `Authorization: Bearer …` and calls back on a 401,
  except on the sign-in call itself, so a wrong password stays on the form.
- `src/router/guards.ts`: signed out goes to `/login?redirect=…`; a screen whose
  `meta.permission` the user lacks goes to the dashboard. Display only: the API
  is what refuses.
- `src/modules/admin/`: `api.ts` (typed calls), `routes.ts`, and the `UsersView`,
  `RolesView` and `FirmView` screens.

## 4. Running it locally

```bash
box server start                 # API on 8600
cd web && npm run dev            # Vite on 5173
```

Open **http://demo.localhost:5173** (not `localhost`, which is no firm) and sign
in as `owner@demo.localhost` / `demo-password-123`. Vite passes the Host on to
the API, which resolves the firm from it. `second.localhost:5173` is the other
demo firm.

## 5. Specs

`tests/specs/integration/api/AdminApiSpec.cfc` covers the endpoints above,
including cross-firm 404s and the lock-out rules. The Vue store and route guard
have Vitest specs beside them.

## 6. Menu and form width

The menu is down the left (`web/src/layouts/SideMenu.vue`), grouped into
categories that open one at a time; below 960px it opens from a button. Pages
for setting the firm up (Firm, Access and Setup) are not in it: they are
`SETTINGS`, listed on the Settings page. The Dashboard stays on its own. Both
lists live in `web/src/layouts/navigation.ts`;
a page the user has no permission for is left out, and so is a category left
empty. A new module adds its pages there. A page reached from another module's
page (`/proceedings/1` from a matter) is listed in that entry's `also`, so the
menu shows where the user is.

Forms opened in a dialog use the `form-dialog` class (in
`web/src/assets/main.css`), which makes them as wide as the list pages: the
1200px content column, and never wider than the window.

Pages that are forms (a contact, an enquiry, the firm) use the full width too:
the form is one full-width column, and the side cards (client, relationships,
identity, consultations) sit side by side below it.
