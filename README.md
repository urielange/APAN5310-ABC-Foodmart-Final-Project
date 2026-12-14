# APAN5310 Final Project: ABC Foodmart
This is the repository that houses all the files associated with the the ABC Foodmart final project that was done for the SQL &amp; Relational Databases course. This includes associated SQL files (.sql), Python files through Jupyter Notebook (.ipynb), sample data files (.py, .csv) and the ERD (.pdf).

## Project Details
* Course: APAN5310 - SQL & Relational Databases
* Team Members: Timerkhan Bikmullin, Angela Ding, Bolun Qi
  
## Table of Contents
1. Database Schema ERD (via LucidChart)
2. CREATE TABLE statements (ABC_Foodmart.sql)
3. ETL Pipeline (ABC_Foodmart_ETL.ipynb)
4. SQL Queries for Metabase (abc_foodmart_queries.sql)
5. Sample data generator script (generate_data.py) & associated files
6. Sample data files (.csv)
   
## Project Overview
### Scenario: ABC Foodmart
"ABC Foodmart" is a neighborhood grocery chain with two locations in Queens NY. They have been around for over 30 years. The new management wants to expand to Brooklyn NY with three new locations. Information on staffing, inventory, vendors, deliveries, sales, accounting, and more has been stored in spreadsheets and paper binders. Decisions have been slow sometimes, and there have been some errors but the system mostly worked okay and the company was making by. But now with the new locations, management wants a better system to handle the data and have real-time dashboards on important aspects of the business. Your team was hired to design this new system.

## Assumptions
This is a list of assumptions that were made in order to better direct the design of the database as a whole. Each set of assumptions is split out into the relevant areas in the database design.

### Store & Staffing
* Each employee works at only one store
* Each employee ahs only one position at a time
* Pay rate belongs to the position, not the individual employee
* Each employee has at most one direct manager, who is also an employee
* Only current information on employees is stored, not historical, so transfer or promotion overwrites the old store or position

### Payroll
* An employee cannot start two shifts at the same time
* An employee cannot have two time-off requests starting on the same date
* Time off is approved by another employee, presumably a manager
* Gross pay = hours x position hourly rate x pay type multiplier
* Payroll is recorded only once per employee, pay per period, per pay type

### Product & Inventory
* Each product belongs to only one category
* A product has only one retail price at a time, but price paid at the time of sale is stored within receipts to adjust for price changes that may occur later due to extenuating circumstances
* Each store tracks its own stock level and shelf location for each product

### Vendor & Delivery
* A vendor can supply many products, and a product can come from many vendors
* Each purchase order goes to only one vendor for one store, and is received by one employee
* The actual cost on an order can differ from the vendor’s standard price
* An order can be partly received

### Sales & Accounting
* Each transaction happens at only one store, is handled by only one employee, and uses only one payment type – split payments like partial cash/partial card are not supported
* Customers are not tracked individually, meaning the there is no customer table and the design records transactions, but not who made them

### Expenses
* Each expense belongs to one store and is paid to only one payee
