---
title: "Working a checklist"
description: "The user's side: attaching a checklist, completing items, and what happens when a gate blocks a save."
---

This chapter is the user's side, in brief, so you know what to tell them. Users
need `CKR_User` and access to the record.

## Attach a checklist

On a record without the checklist, select **New Checklist**, choose a Published
template, optionally set a due date, and select **Create Checklist**. The list
shows active templates for the object that have a Published version. A record
can have only one checklist per template.

![The New Checklist quick action on an Account](../images/admin-guide/create-action.png)

## Complete items

The checklist viewer on the record page shows each checklist in an accordion,
with its progress. Users check items off; items that need an explanation ask
for one as text or from a picklist. Users can also add their own ad hoc items;
these never count toward completion. Every change — completion, answer,
explanation, assignee, ad hoc item label and explanation settings, and ad hoc
additions or removals — is recorded in the audit history. Removal events retain
the removed item's label, final answer and original item Id. A checked item with
a required explanation stays incomplete until an explanation is entered. The
viewer's item details dialog uses the same save rules as the row. A save whose
item changed after the page or dialog loaded is rejected with a refresh prompt;
refresh or reopen the item before saving again. The due date is evaluated each
time the checklist is viewed.

An operator with CheckR Audit Maintenance and item delete access can remove an
ad hoc item. Export the item and its history first.

Items keep their place in the template's sort order as users work, with new
ad hoc items placed after existing items that have a sort order.

![The checklist viewer on an Account with an incomplete checklist](../images/admin-guide/record-viewer.png)

Whether a user may complete items depends on the version's completion access
mode (see [Authoring a template](04-authoring-a-template.md#completion-access-mode)).

## When a save is blocked

If a user changes a gated field while the checklist is incomplete, the save
fails with the rule's error message:

![A save blocked by a gate rule](../images/admin-guide/gate-blocked.png)

Tell users to finish the checklist's required items and save again. If that is
not the right answer, follow the
[gate-blocking-saves runbook](../runbooks/gate-blocking-saves.md).
