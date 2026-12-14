# Cisco IOS TCL IVR Scripts

A collection of lightweight, production-ready TCL IVR (Interactive Voice Response / Auto-Attendant) scripts for physical and virtual Cisco IOS / IOS-XE voice gateways (ISR, ASR, CSR 1000v / C8000v).

## Why TCL IVR Instead of UCCX?

Cisco Unified Contact Center Express (UCCX) is a powerful enterprise contact center platform, but it is often overkill for standard call-routing needs:

* **Heavy Virtualized Footprint:** Deploying UCCX in a virtualized environment (VMware ESXi) requires dedicated, resource-heavy VMs alongside additional licensing.
* **Strict Compatibility Matrices:** UCCX enforces tight version dependencies across the entire Cisco UC stack (CUCM and IM&P), making upgrades complex and risky.
* **High Operational Overhead:** Designing, supporting, and troubleshooting UCCX integrations demands specialized, highly skilled UC engineers.

For many organizations, full contact center capabilities are simply unnecessary. Even in **100% virtualized infrastructures**, running native **TCL IVR scripts directly on a virtual voice gateway (e.g., Cisco CSR 1000v / vCUBE)** eliminates dedicated application servers while providing reliable auto-attendant features, time-of-day routing, and failover handling out of the box.

### Virtualized Footprint Comparison (Minimum OVA Requirements)

| Parameter | Cisco UCCX (100 Agents OVA) | Cisco CSR 1000v (vCUBE / Gateway) |
| :--- | :--- | :--- |
| **Environment** | Virtualized (VMware ESXi) | Virtualized (ESXi, KVM, Hyper-V, Cloud) |
| **vCPU** | 2 vCPU (strict CPU reservation) | 1 vCPU |
| **vRAM** | 10–16 GB RAM (up to 20 GB in v15) | 4 GB RAM |
| **Storage (vDisk)** | 146 GB (up to 2× 146 GB for larger profiles) | 8 GB |
| **Role** | Dedicated Contact Center VM | Dedicated VCSR1000 iOS VM |

*(Note: If you already run CSR 1000v or a physical ISR as your CME/CUBE, adding TCL IVR requires **zero additional VMs, vCPU, or RAM**.)*

## Available Scripts

| Script | Description | Documentation |
| :--- | :--- | :--- |
| `vm-universal.tcl` *(rename to match your file)* | Auto-attendant with direct extension dialing, digit-by-digit regex validation, business hours/holiday checks, and operator failover. | [Read in Wiki](../../wiki/Direct-Extension-IVR) |
| `vm-universal-menu.tcl` *(rename to match your file)* | Interactive voice menu routing callers to departments or services based on DTMF keypresses. | [Read in Wiki](../../wiki/DTMF-Menu-IVR) |

## Key Features

* **Zero Extra Footprint:** Runs natively on physical or virtual Cisco IOS / IOS-XE routers without external servers or third-party dependencies.
* **Time-of-Day & Holiday Routing:** Built-in checks for working hours, weekends, and public holidays with timezone support.
* **Flexible Call Handling:** Supports both direct extension entry (with real-time pattern validation) and structured DTMF menu navigation.
* **Failover & Redundancy:** Handles busy/no-answer states with retry attempts, fallback to a local operator, or routing to a backup call center.
* **CLI-Driven Configuration:** All key variables (timers, prefixes, regex masks, operator numbers, and audio file names) are managed via Cisco IOS `application` parameters without modifying the TCL source code.

## Documentation

Detailed breakdowns of the Finite State Machines (FSM), CLI `param` references, audio file requirements (`.au` G.711 8kHz mono), and `dial-peer` configuration examples are available in the **[GitHub Wiki](../../wiki)**.

