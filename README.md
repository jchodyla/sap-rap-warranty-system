# SAP Warranty Claim Management - ABAP RESTful Application Programming Model (RAP)

A transactional warranty claim management application built from the ground up on the **ABAP RESTful Application Programming Model (RAP)** in the **SAP BTP ABAP Environment**, following **ABAP Cloud** and **clean core** principles.

The application manages warranty claims for vehicles: a claim header with multiple part-replacement items, automatic total calculation, business rule validation, and a status-driven approval workflow - exposed as an OData V4 service and consumed by a generated SAP Fiori Elements UI.

---

## Table of Contents

- [Why this project](#why-this-project)
- [What it demonstrates](#what-it-demonstrates)
- [Architecture](#architecture)
- [Data model](#data-model)
- [Object reference](#object-reference)
- [Business logic](#business-logic)
- [Status workflow](#status-workflow)
- [The generated UI](#the-generated-ui)
- [Deployment](#deployment)
- [RAP concepts used](#rap-concepts-used)
- [Known limitations](#known-limitations)
- [Roadmap](#roadmap)

---

## Why this project

I work daily as an ABAP developer on a large international warranty system built primarily on the FI module - a mature codebase using classic ABAP and ABAP Objects. This project rebuilds a slice of that domain on SAP's current strategic stack, to demonstrate the modern equivalent of work I already do in production: RAP business objects instead of hand-written CRUD, CDS views instead of direct table access, annotation-driven Fiori instead of dynpro, and clean-core extensibility instead of core modification.

The domain is deliberately familiar. The technology is deliberately not.

---

## What it demonstrates

| Area | Implemented |
|---|---|
| Data modelling | Two-level composition (header -> items), UUID keys, admin/ETag fields |
| CDS | Base view entities, projection views, compositions, `association to parent` |
| RAP | Managed implementation, draft handling, ETags, feature control |
| Business logic | 2 determinations, 3 validations, 3 actions |
| Service exposure | Service definition + OData V4 UI binding |
| UI | Fiori Elements List Report + Object Page, driven entirely by annotations |
| ABAP | EML (`MODIFY ENTITIES`, `READ ENTITIES`, `COMMIT ENTITIES`), deep create |
| Practices | ABAP Cloud language version, `strict ( 2 )` syntax check, abapGit version control |

---

## Architecture

The application follows the standard RAP layered architecture. Each layer has a single responsibility, and the layer above consumes only the layer below.

```
┌──────────────────────────────────────────────────────────────┐
│  SAP Fiori Elements (List Report + Object Page)              │
│  generated at runtime from UI annotations                    │
└──────────────────────────────┬───────────────────────────────┘
                               │  OData V4
┌──────────────────────────────┴───────────────────────────────┐
│  SERVICE LAYER                                               │
│  ZUI_WARRANTYCLAIM_O4_V4   (Service Binding, OData V4 - UI)  │
│  ZUI_WARRANTYCLAIM_O4      (Service Definition)              │
└──────────────────────────────┬───────────────────────────────┘
                               │
┌──────────────────────────────┴───────────────────────────────┐
│  PROJECTION / CONSUMPTION LAYER                              │
│  ZC_WarrantyClaim  ──┐                                       │
│  ZC_WarrantyItem     │  + Metadata Extensions (UI annots.)   │
│  ZC_WARRANTYCLAIM    │  (projection behavior definition)     │
└──────────────────────┼───────────────────────────────────────┘
                       │  projection on
┌──────────────────────┴───────────────────────────────────────┐
│  BUSINESS OBJECT LAYER                                       │
│  ZR_WarrantyClaim / ZR_WarrantyItem   (base view entities)   │
│  ZR_WARRANTYCLAIM                     (behavior definition)  │
│  ZBP_R_WARRANTYCLAIM                  (behavior pool)        │
│      ├── lhc_Claim   determinations, validations, actions     │
│      └── lhc_Item    validations, total calculation           │
└──────────────────────┬───────────────────────────────────────┘
                       │  select from
┌──────────────────────┴───────────────────────────────────────┐
│  PERSISTENCE LAYER                                           │
│  ZWARRANTY_CLAIM  ZWARRANTY_ITEM      (active data)          │
│  ZWARRANTY_CLM_D  ZWARRANTY_ITEM_D    (draft data)           │
└──────────────────────────────────────────────────────────────┘
```

**Why two CDS layers?** The `ZR_` (root/base) layer is the stable, reusable business object model with all fields and the full behavior contract. The `ZC_` (consumption/projection) layer is a use-case-specific slice of it. Multiple projections can sit over one base model - for example, separate services for claim clerks and approvers - without duplicating business logic. This separation is a core clean-core pattern.

---

## Data model

```
ZR_WarrantyClaim  (root, draft-enabled)
│
│  ClaimUUID (key, managed)      ClaimID          VehicleID (VIN)
│  CustomerName                  ClaimDate        PurchaseDate
│  Description                   TotalAmount <-- calculated
│  CurrencyCode                  OverallStatus <-- workflow-driven
│  + administrative & ETag fields
│
└── composition [0..*] _Item --> ZR_WarrantyItem
                                 │
                                 ItemUUID (key, managed)
                                 ParentUUID
                                 ItemID           PartNumber
                                 PartDescription  Quantity / QuantityUnit
                                 ItemAmount / CurrencyCode
                                 + local ETag field
                                 │
                                 └── association to parent _Claim
```

**Key design decisions:**

- **UUID primary keys** rather than semantic keys - required for RAP managed draft handling, and it decouples identity from business meaning.
- **`composition` + `association to parent`** rather than a plain association - this makes the claim and its items a single business object with one transactional and locking scope. Deleting a claim deletes its items; locking a claim locks the tree.
- **Administrative fields** (`created_by`, `created_at`, `last_changed_by`, `last_changed_at`, `local_last_changed_at`) are filled automatically by the framework. `last_changed_at` is the **total ETag** on the root; `local_last_changed_at` is the **local ETag** on each entity. Together they drive optimistic concurrency control.

---

## Object reference

### Database tables

| Object | Type | Purpose |
|---|---|---|
| `ZWARRANTY_CLAIM` | Table | Active persistence for claim headers. Includes admin and ETag fields managed by RAP. |
| `ZWARRANTY_ITEM` | Table | Active persistence for claim items. `parent_uuid` links each item to its claim. |
| `ZWARRANTY_CLM_D` | Table | Draft persistence for claim headers. Mirrors the active table plus the `%admin` draft include (`sych_bdl_draft_admin_inc`). |
| `ZWARRANTY_ITEM_D` | Table | Draft persistence for claim items, same pattern. |

Draft tables hold in-progress user edits. Nothing reaches the active tables until the draft is activated (saved), which is what allows users to abandon changes safely.

### CDS view entities

| Object | Type | Purpose |
|---|---|---|
| `ZR_WarrantyClaim` | Root view entity | Base model for the claim header. Declares the `composition [0..*] of ZR_WarrantyItem`, exposes all fields with semantic annotations (currency reference, user/timestamp semantics for ETag handling). This is the stable interface layer. |
| `ZR_WarrantyItem` | View entity | Base model for claim items. Declares `association to parent ZR_WarrantyClaim`, closing the composition relationship. |
| `ZC_WarrantyClaim` | Projection (root) | Consumption view over `ZR_WarrantyClaim`, marked `provider contract transactional_query`. Redirects the composition to the projected child. This is what the OData service actually exposes. |
| `ZC_WarrantyItem` | Projection | Consumption view over `ZR_WarrantyItem`, with the parent association redirected to `ZC_WarrantyClaim`. |

### Metadata extensions

| Object | Purpose |
|---|---|
| `ZC_WARRANTYCLAIM` (MDE) | All UI annotations for the claim: `headerInfo` (object page title/subtitle), `facet` definitions (Claim Details section and the Items table section), `lineItem` (list report columns), `identification` (object page fields), `selectionField` (filter bar), plus the three workflow action buttons. Technical fields are hidden with `@UI.hidden`. |
| `ZC_WARRANTYITEM` (MDE) | UI annotations for items: line item columns for the nested table and identification fields for the item detail view. |

UI annotations are kept in metadata extensions rather than inline in the CDS views, so the data model stays free of presentation concerns and the UI layer can be changed independently.

### Behavior definitions and implementation

| Object | Type | Purpose |
|---|---|---|
| `ZR_WARRANTYCLAIM` | Behavior definition (managed) | The heart of the business object. Declares `managed` implementation, `with draft`, the draft tables, locking (`lock master total etag` / `lock dependent by _Claim`), ETags, managed UUID numbering, mandatory and readonly fields, field-to-column mapping, the five draft actions, and all determinations, validations and actions. |
| `ZC_WARRANTYCLAIM` | Behavior definition (projection) | Projects the operations the service exposes: `use create/update/delete`, `use draft`, the draft actions, and the three business actions. Controls what a given service is allowed to do. |
| `ZBP_R_WARRANTYCLAIM` | Behavior pool (ABAP class) | `ABSTRACT FINAL FOR BEHAVIOR OF zr_warrantyclaim`. Hosts the local handler classes: `lhc_Claim` (header determinations, validations, actions, feature control) and `lhc_Item` (item validations and total calculation). |

### Service exposure

| Object | Type | Purpose |
|---|---|---|
| `ZUI_WARRANTYCLAIM_O4` | Service definition | Declares which entities are exposed and under what external names: `ZC_WarrantyClaim as Claim`, `ZC_WarrantyItem as Item`. |
| `ZUI_WARRANTYCLAIM_O4_V4` | Service binding | Binds the service definition to the **OData V4 - UI** protocol and publishes it, generating the OData metadata document consumed by Fiori Elements. |

### Utility

| Object | Type | Purpose |
|---|---|---|
| `ZCL_WARRANTY_DATA_GEN` | ABAP class (`if_oo_adt_classrun`) | Test data generator. Creates three sample claims with items in a single deep-create using EML, then commits. Demonstrates `%cid` / `%cid_ref` / `%target` for creating a parent and its children in one transactional request. Run with F9 in ADT. |

---

## Business logic

### Determinations

Determinations are framework-triggered methods that derive field values. They run inside the transaction, in local mode, which is how they can write to fields that are `readonly` for external consumers.

**`setInitialStatus`** - `on modify { create; }` on the claim
Sets `OverallStatus = 'N'` (New) whenever a claim is created and no status is set. Guarantees every claim enters the workflow in a defined state.

**`calculateTotalAmount`** - `on modify { create; update; }` on the item
When any item is created or changed, navigates from the item to its parent claim (`BY \_Claim`), reads all sibling items (`BY \_Item`), sums `ItemAmount`, and writes the result to the claim's `TotalAmount`. This is why `TotalAmount` is `readonly` - it is derived, never entered.

### Validations

Validations are `on save` checks that block activation of invalid data. Each is registered with the `Prepare` draft action so it runs when the user saves a draft - the point at which users expect to see errors.

| Validation | Entity | Rules |
|---|---|---|
| `validateDates` | Claim | Claim date is mandatory; claim date must not precede the purchase date; claim date must not be in the future. |
| `validateCustomer` | Claim | Customer name is mandatory. |
| `validateAmount` | Item | Item amount must be greater than zero; quantity must be greater than zero. |

Messages are bound to the offending field via `%element-<FieldName>`, so Fiori Elements highlights the specific input rather than showing a generic error. `%state_area` groups messages so stale ones clear automatically once the user corrects the value.

### Actions

Three instance actions drive the workflow, each returning `$self` so the UI refreshes with the new state.

| Action | Transition | Message |
|---|---|---|
| `submitClaim` | New -> Submitted | Success: claim submitted for approval |
| `approveClaim` | Submitted -> Approved | Success: claim approved |
| `rejectClaim` | Submitted -> Rejected | Warning: claim rejected |

### Instance feature control

`get_instance_features` enables and disables the action buttons per record based on the current status:

- Status **N** (New) -> only *Submit* is enabled
- Status **S** (Submitted) -> only *Approve* and *Reject* are enabled
- Status **A** / **R** (final) -> all actions disabled

The workflow is therefore enforced by the business object itself, not by the UI. Any consumer of the OData service - a different Fiori app, a mobile client, an integration - gets the same rules.

---

## Status workflow

```
                    ┌─────────┐
        create ──-->│  N New  │
                    └────┬────┘
                         │ submitClaim
                         ▼
                  ┌──────────────┐
                  │ S Submitted  │
                  └───┬──────┬───┘
         approveClaim │      │ rejectClaim
                      ▼      ▼
            ┌────────────┐ ┌────────────┐
            │ A Approved │ │ R Rejected │
            └────────────┘ └────────────┘
                  (final)      (final)
```

---

## The generated UI

No JavaScript, no UI5 views, no controllers were written. The entire user interface is generated at runtime by SAP Fiori Elements from the OData metadata and the UI annotations in the metadata extensions.

**List Report** - filter bar (Claim ID, Vehicle ID, Claim Date, Editing Status), sortable and configurable columns, Create/Delete, and the three workflow actions available on selected rows.
![List Report](docs/list-report.png)

**Object Page** - header showing Claim ID and customer, a *Claim Details* section, a nested *Items* table, draft-aware Edit/Save/Cancel, and status-dependent action buttons.
![Object Page](docs/object-page.png)

**Draft handling** - clicking *Edit* creates a private working copy. Unsaved changes survive closing the browser and reappear via the *Editing Status* filter. Validations fire on save; the record is only activated once it passes.
![Validation](docs/validation.png)

---

## Deployment

**Prerequisites**

- SAP BTP ABAP Environment (trial or productive) - an [ABAP trial](https://developers.sap.com/tutorials/abap-environment-trial-onboarding.html) is sufficient
- Eclipse IDE with [ABAP Development Tools (ADT)](https://tools.hana.ondemand.com/)
- [abapGit plugin for ADT](https://eclipse.abapgit.org/updatesite/)

**Steps**

1. Create an ABAP Cloud Project in ADT pointing at your ABAP environment instance.
2. Create package `ZWARRANTY` under `ZLOCAL` (software component `ZLOCAL`, ABAP language version *ABAP for Cloud Development*).
3. In the **abapGit Repositories** view, link this repository to `ZWARRANTY` with folder logic `PREFIX` and pull.
4. Select all objects in the package and activate. The base and projection CDS views reference each other, so activate each pair together as one unit.
5. Open service binding `ZUI_WARRANTYCLAIM_O4_V4` and choose **Publish**.
6. Run `ZCL_WARRANTY_DATA_GEN` (F9) to load sample data.
7. Select the `Claim` entity set in the service binding and choose **Preview**.

---

## RAP concepts used

Reference for the terminology in this repository:

| Concept | Meaning in this project |
|---|---|
| **Managed implementation** | The framework provides all CRUD persistence. No `SELECT`, `UPDATE`, `COMMIT WORK` or lock handling is written by hand. |
| **Draft** | A private, persisted working copy of an instance. Enables Edit/Save/Cancel semantics and deferred validation. |
| **`%tky`** | Transactional key - key fields plus the draft indicator. Addresses an instance in either draft or active state. |
| **`%cid` / `%cid_ref`** | Content IDs used to reference instances that have no key yet, enabling deep create of a parent and its children in one request. |
| **EML** | Entity Manipulation Language - `READ ENTITIES`, `MODIFY ENTITIES`, `COMMIT ENTITIES`. How ABAP code interacts with a RAP business object. |
| **`IN LOCAL MODE`** | Bypasses feature control and authorization inside handler methods, allowing derived fields that are externally `readonly` to be written. |
| **ETag** | Optimistic concurrency token. The *total ETag* on the root detects changes anywhere in the composition tree. |
| **Feature control** | Static or instance-based enabling/disabling of operations and fields. Used here to enforce the status workflow. |
| **`strict ( 2 )`** | The most recent behavior-definition syntax check level, requiring explicit declaration of draft actions and stricter consistency. |
| **Clean core** | Building on released APIs and side-by-side extensions rather than modifying SAP standard, so custom code survives upgrades. |

---

## Known limitations

Deliberately scoped out; documented rather than hidden.

- **Total recalculation on item deletion.** `calculateTotalAmount` triggers on item create and update. On deletion the parent cannot be reached from the deleted instance's key, so the total is not refreshed. A production implementation would handle this via a determination on the root or a save-sequence hook.
- **Authorization is not implemented.** `authorizationCheck: #NOT_REQUIRED` and there is no global authorization check or CDS access control (DCL). A productive version would add a DCL role and a global authorization implementation.
- **Status values are hard-coded characters** rather than a checked domain with a text table, so the UI displays `N`/`S`/`A`/`R` instead of descriptive labels and criticality colouring.
- **No value helps.** Vehicle and customer are free-text; a real system would use value helps against master data.
- **Single currency assumption.** The total sums item amounts without currency conversion; mixed-currency items would need conversion logic.
- **No unit tests.** ABAP Unit tests with a RAP test double framework would be the natural next addition.

---

## Roadmap

Planned extensions, roughly in order:

1. Status as a proper domain with text table, criticality annotations and coloured status display
2. ABAP Unit tests using the RAP business object test double framework
3. Value helps for vehicle and customer master data
4. A business event raised on claim approval, consumable via SAP Event Mesh
5. An analytical CDS view for claim volume and value by status and country
6. Side-by-side extension calling an external VIN decoder API through SAP Integration Suite

---

## Author

**Jakub Chodyła** - SAP ABAP Developer, Wrocław, Poland

Built as a self-directed project to demonstrate ABAP Cloud and RAP development alongside three years of production ABAP experience on an international warranty platform.
