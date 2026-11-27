# Credify: GCP to AWS Migration

Infrastructure as code for migrating Credify, a fictional Nigerian digital lender, from Google Cloud to AWS. Built in Terraform as the capstone project of the Univaciti TeSA Cloud Engineering programme (2026).

The brief asked for a platform that is faster, highly available and cheaper to run. This repository is my build of that design in a lab account: 151 AWS resources in `af-south-1` (Cape Town), load-tested before and after database tuning, then torn down with Terraform.

## Results

The same load test (20 concurrent users for 60 seconds) was run before and after tuning, on the same infrastructure.

| Endpoint | p95 before | p95 after | Target |
|---|---|---|---|
| Customer loan lookup | 31,619 ms | 95 ms | under 150 ms |
| Portfolio report | 60,032 ms (timed out) | 93 ms | under 800 ms |
| Loan repayments | 36,480 ms | 97 ms | n/a |
| Loan application | 60,024 ms | 75 ms | n/a |
| Throughput | 1.4 req/s | 777 req/s | n/a |
| Errors | 7 | 0 | n/a |

The gain came from fixing the queries, not from adding hardware. Every database stayed on `db.t4g.micro`, the smallest class the account allowed.

On cost, the group's AWS Pricing Calculator estimate for the proposed design was US$4,932 a month. That is 26% below a like-for-like lift-and-shift (US$6,689) and 18% below Credify's existing Google Cloud bill (US$5,982).

## Architecture

![Architecture of the lab build](docs/architecture.png)

1. Users reach CloudFront over HTTPS. AWS WAF is attached to the distribution.
2. The static dashboard is served from a private S3 bucket through Origin Access Control.
3. `/api/*` and `/web*` are forwarded to an Application Load Balancer. The ALB accepts traffic only from the CloudFront managed prefix list.
4. The API (Node.js) runs on ECS Fargate in private application subnets.
5. The API calls the LMS ledger service through ECS Service Connect. The LMS is not exposed on the load balancer.
6. Data lives in RDS PostgreSQL (core, plus a read replica for reports) and RDS MariaDB (ledger). Odoo ERP has its own PostgreSQL instance.

A management instance in its own subnet, reached through Session Manager, is used for database administration and load testing.

### Network

| Tier | AZ a | AZ b | Internet route |
|---|---|---|---|
| Public (ALB, NAT) | 10.116.0.0/24 | 10.116.1.0/24 | Internet gateway |
| Application (ECS tasks) | 10.116.10.0/24 | 10.116.11.0/24 | NAT gateway |
| Data (RDS) | 10.116.20.0/24 | 10.116.21.0/24 | None |
| Management | 10.116.30.0/24 | n/a | NAT gateway |

The VPC is `10.116.0.0/16`, and an S3 gateway endpoint keeps S3 traffic off the internet.

### Security

- Security groups are chained by reference, not by IP range: ALB to API, API to LMS and ERP, each service to its own database only. No database is reachable from the internet (`publicly_accessible = false`, no route out of the data subnets).
- There is no SSH. Administration goes through Systems Manager Session Manager.
- Database credentials are kept in Secrets Manager and injected into tasks at start-up. Nothing sensitive is stored in this repository.
- Storage is encrypted on every RDS instance. Both engines enforce TLS (`rds.force_ssl` on PostgreSQL 16, `require_secure_transport` on MariaDB 11.8), and the API and LMS connect with TLS.
- ECR repositories are immutable with scan on push. All S3 buckets block public access and deny non-HTTPS requests.

### Resilience and monitoring

- The three primary databases are Multi-AZ, with 7-day automated backups and deletion protection.
- ECS services are placed across both Availability Zones' application subnets, and the API runs two tasks.
- A CloudWatch dashboard covers the services, plus five alarms: CPU and free storage on both main databases, and API 5xx errors.

## Performance tuning

The starter databases shipped with primary keys only, which reproduced Credify's real problem. I recorded a baseline first, then applied each change and measured again.

1. **Diagnosis.** `EXPLAIN (ANALYZE, BUFFERS)` showed a parallel sequential scan of the whole `loans` table to return two rows for one customer.
2. **Indexes.** Five PostgreSQL indexes were created with `CREATE INDEX CONCURRENTLY`, so no table was locked:
   - `loans(customer_id)`
   - `loans(status, disbursed_at)`
   - `repayments(loan_id)`
   - `repayments(paid_at)`
   - a unique index on `customers(email)`

   After the indexes, the same query used an index scan and read 11 buffers instead of 3,707.
3. **Ledger indexes.** Two MariaDB indexes on `ledger_entries`: `(loan_id, created_at)` and `(created_at)`.
4. **Materialised view.** `portfolio_summary` pre-computes the portfolio report: loan count, principal and amount repaid by loan status and state over the last 365 days. That is 40 rows instead of an aggregation over 1.5 million repayments. A unique index allows `REFRESH MATERIALIZED VIEW CONCURRENTLY` without blocking readers.
5. **Read replica.** Reporting queries were moved to a PostgreSQL read replica so they no longer compete with customer traffic.

The test data set was 100,000 customers, 300,000 loans, 1.5 million repayments and 500,000 ledger entries.

## Repository layout

```
credify-terraform/environments/prod-lab/
  main.tf               Providers, default tags, VPC, 7 subnets, IGW, NAT, route tables, S3 endpoint
  variables.tf          Region, CIDR, database classes, Multi-AZ, image tags, task counts, tuning switches
  security_groups.tf    Security groups and every ingress/egress rule
  rds.tf                Core PostgreSQL, read replica, MariaDB, ERP PostgreSQL, secrets
  ecr.tf                Immutable, scan-on-push image repositories
  ecs.tf                Fargate cluster and Service Connect namespace
  ecs_services.tf       Task definitions and services for the API, LMS and Odoo
  alb.tf                Load balancer, target groups, listener rules
  cloudfront.tf         Distribution, private S3 origin with OAC, path behaviours
  waf.tf                WAF web ACL (CLOUDFRONT scope, us-east-1) and logging
  iam.tf, ec2.tf        Task roles, management instance and its role
  storage.tf            Documents, logs and backup-export buckets
  cloudwatch.tf         Log groups, dashboard and alarms
  outputs.tf            Endpoints, URLs and secret ARNs
backend/                API and LMS services (Node.js, Dockerfiles)
db/                     Schema, seed and optimisation scripts (PostgreSQL and MariaDB)
erp/                    Odoo reference compose file
frontend/               Static dashboard
tools/loadtest.js       Load test used for the before and after results
```

The configuration is a single root module split by component. It uses `for_each` for subnets, buckets and CloudFront behaviours, and `count` for optional resources (the NAT gateway and the read replica).

The application code, seed data and load test came from the programme's starter kit; see [docs/STARTER_KIT.md](docs/STARTER_KIT.md). The infrastructure, the tuning, and the TLS change to the LMS database connection are my work.

## Deploying

Requirements: Terraform 1.6 or later, the AWS CLI with a named profile, and Docker.

```bash
cd credify-terraform/environments/prod-lab
cp terraform.tfvars.example terraform.tfvars   # set your profile and region
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

After the first apply:

1. Build and push the API and LMS images to the repositories in `terraform output`.
2. Load the schema and seed from the management instance (`db/`).
3. Run `tools/loadtest.js` for a baseline before applying `db/*/03_optimise.sql`.

To tear down:

1. Turn off deletion protection on the three primary databases.
2. Empty the S3 buckets and ECR repositories.
3. Run `terraform destroy`.

## Engineering notes

I resolved fifteen deployment issues during the build. The most instructive:

- **Service Control Policy.** An organisation policy denied the planned database classes. I proved `db.t4g.micro` was allowed and moved all databases to it, which turned out to strengthen the result.
- **WAF region.** A WAF for CloudFront must be created in `us-east-1`. I used an aliased provider for the WAF only.
- **Odoo behind CloudFront.** Login redirected to the ALB hostname because CloudFront replaced the Host header. I fixed it with the `Managed-AllViewer` origin request policy on the `/web*` behaviours.
- **Health check loop.** Odoo was killed by a failing health check while it built its first database. I moved the health check to `/web/health`, which reports the process, not a database.
- **No private DNS.** The lab account denied Route 53 hosted zones, so services discover each other through a Cloud Map HTTP namespace with ECS Service Connect.

## Production design

![Target production design](docs/target-production-design.png)

The group's architecture decision record goes beyond the lab:

- A dedicated production VPC with a pilot-light disaster recovery copy in Ireland.
- ElastiCache Redis, KMS customer-managed keys, AWS Config and mandatory cost-allocation tags.
- Dev and staging in a separate account, scheduled off outside working hours.
- Migration with AWS DMS, followed by a rehearsed cutover with a tested rollback.

Before running this for real I would also:

- Split the configuration into reusable modules (network, data, compute, edge) with S3 remote state and locking, instantiated per environment.
- Add HTTPS between CloudFront and the ALB with an ACM certificate.
- Verify the RDS CA certificate on every database connection.
- Run `terraform plan` and image builds in a CI pipeline with OIDC.

## Author

Oladimeji Eniola, Cloud and DevOps Engineer
[LinkedIn](https://www.linkedin.com/in/eniola-oladimeji-29a1a63b1) · [GitHub](https://github.com/Kitancodes)
