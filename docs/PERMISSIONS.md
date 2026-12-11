# Default role permissions (proposal, confirm before launch)

| Permission | admin | manager | supervisor | staff | buggy_driver |
|---|:-:|:-:|:-:|:-:|:-:|
| people.manage, settings.manage | x | x | | | |
| roles.manage | x | | | | |
| audit.view | x | x | x | | |
| tasks.view_all/create/assign/cancel | x | x | x | | |
| checklists.manage, shifts.manage, handovers.manage, announcements.manage, reports.view | x | x | x | | |
| cash.view, guest_data.view | x | x | x | | |
| cash.handle | x | x | x | x | |
| fleet.request | x | x | x | x | |
| fleet.dispatch, fleet.supervise | x | x | x | | |
| fleet.drive | x | x | | | x |
| fleet.expenses, fleet.admin | x | x | | | |
| courts.view, courts.book | x | x | x | x | |
| courts.manage | x | x | x | | |

Rules enforced in the database: a manager (people.manage) cannot grant the admin role; only roles.manage can.
System roles cannot be deleted. Audit events cannot be modified by API roles.
