# Product

<!-- impeccable:product-schema 1 -->

## Platform

android

## Stack

Flutter (Dart) with supabase_flutter, fixed by the course proposal. Android APK is the demo target on the presenter's phone. A Flutter web build of the same code runs on a laptop for testing.

## Users

Residents of a home who switch appliances on and off from their phone, in three access levels: Home Admin (sets up the home, members and hardware), Home User Power (manages appliance assignments), Home User General (controls appliances, sees their own history). For this build the evaluator is the CS355 instructor at the Interim Demo, who watches a two-person team walk through the screens.

## Product Purpose

Control household appliances by familiar names instead of switch numbers, and keep an honest record of who asked for what, where, when, and whether the controller confirmed it. Success at the Interim Demo means every screen in the submitted ERD document works against the real PostgreSQL schema, including the Room All Off transaction and its mixed results.

## Positioning

The app never pretends a command worked. Requested state and confirmed state are separate, and a missing acknowledgment shows as Unconfirmed, not success.

## Operating Context

Source documents: `Project Proposal_L6_Smart Home Control System.pdf` and `ERD_Group_1.pdf` (graded deliverables). A software switchboard simulator stands in for hardware. Times display in Asia/Karachi. Group: Azyan Ahmed (aa10287), Youshae Bin Mansoor (yj09759), Section L6.

## Capabilities and Constraints

Modules: account and home access, home and hardware setup (rooms, switchboards, switches), appliance assignment, control and activity logging. Out of scope: billing, energy use, scheduling, AI, public registration. All writes go through database functions that recheck access. Logs are append-only. Terminology from the ERD: home, room, switchboard, switch (S1..Sn), appliance, request, action, Pending / Confirmed / Failed / Unconfirmed.

## Brand Commitments

The wireframes in both submitted PDFs are the visual authority: light sage ground, white surfaces, deep green primary buttons, outlined secondary buttons, bottom navigation with Homes, Rooms, Activity, Setup. Screen order, fields and button labels follow those figures.

## Evidence on Hand

Demo accounts and sample data come from `tool/seed_demo.py` (synthetic: Amina, Sara, Omar, Bilal at example.com). No real households or users exist.

## Product Principles

- Show the database's truth: confirmed state, pending state, and failures are never blurred.
- Controls appear only for roles that may use them. The server still rechecks every write.
- Familiar Android behavior over novelty: the demo audience should never wonder how to operate a screen.
- Every rejected action explains the rule that blocked it.
