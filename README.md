# FoodSave — Smart Perishable Inventory Management & Expiry-Based Scheduling System

![FoodSave](FoodSave-banner.png)

A Linux Shell (Bash) project for managing perishable products, stock, expiry dates, discounts, sales, and reports. The separate OS Lab menu has been removed.

## Run

```bash
unzip FoodSave_No_OS_Lab.zip
cd FoodSave
chmod +x main.sh
./main.sh
```

Requirements: Linux/Ubuntu, Bash 4+, `flock`, `awk`, `sed`, `sort`, `sha256sum`, and standard Linux utilities.

Sample data is created automatically on first run.

Default accounts:
- Admin: `admin` / `admin123`
- Staff: `staff` / `staff123`

## Main features

1. **Admin Login** — login before entering the main menu; passwords are stored as SHA-256 hashes.
2. **Product Management** — add, view, update, delete, and search products.
3. **Inventory Management** — restock, view low stock, calculate stock value, and write off expired stock.
4. **EEF Scheduler** — organize perishable product batches by earliest expiry first and compare scheduling policies.
5. **Expiry Alert** — scan expiry dates, view alerts, and start/stop/check the background expiry monitor.
6. **Discount Management** — calculate expiry-based discounts and export flash-sale information.
7. **Sales Management** — sell products by batch ID or product name; stock is updated after a sale.
8. **Generate Reports** — create daily, monthly, and waste reports.
9. **Exit** — safely leave the application.

## Main menu

After successful login, the application displays:

```text
1. Product Management
2. Inventory Management
3. EEF Scheduler
4. Expiry Alert
5. Discount Management
6. Sales Management
7. Generate Reports
0. Exit
```

## Project structure

```text
FoodSave/
├── main.sh
├── login.sh
├── lib/
│   └── common.sh
├── modules/
│   ├── product.sh
│   ├── inventory.sh
│   ├── eef_scheduler.sh
│   ├── expiry_check.sh
│   ├── expiry_alert.sh
│   ├── monitor_daemon.sh
│   ├── discount.sh
│   ├── sales.sh
│   └── report.sh
├── database/
├── logs/
├── reports/
└── run/
```

## Data formats

- `products.txt`: product and inventory records.
- `sales.txt`: sales date, product, quantity, unit price, discount, and total.
- `users.txt`: username, password hash, and role.

## Discount policy

The default expiry-based discount rules are defined in `lib/common.sh`. Expired products are not sellable.

## Notes

- The OS Lab menu and its separate OS demonstration module are not included in this version.
- Background expiry monitoring remains available inside **Expiry Alert**, because it is part of the expiry-management feature.
- The project uses flat-file storage under `database/`, and creates the required files and sample records on first run.
