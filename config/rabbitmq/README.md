

# RabbitMQ Home-Lab

## Overview

The Home-Lab RabbitMQ broker simulates the DMZ-side broker and connects to the central RabbitMQ Cloud broker.

The integration uses RabbitMQ Shovel to transfer messages between both brokers. The actual file transfer is handled separately through S3-compatible object storage (RustFS / STACKIT Object Storage).

## Architecture

```text
             Cloud / Kubernetes
             ┌──────────────────┐
             │ Java Producer    │
             │       │          │
             │       ▼          │
             │ RabbitMQ Cloud   │
             │ export.out       │
             │ status.in        │
             └────────┬─────────┘
                      │ AMQPS
                      │
                 Dynamic Shovel
                      │
             ┌────────▼─────────┐
             │ Home-Lab RabbitMQ│
             │                  │
             │ dmz_quarantine   │
             │       │          │
             │   Fake Scanner   │
             │       │          │
             │ dmz_released     │
             │       │          │
             │ dmz_outbound     │
             └──────────────────┘
```

## Components

| Component | Purpose |
|---|---|
| RabbitMQ 4.4 | Local broker running in Docker |
| Caddy | TLS termination for management UI |
| RabbitMQ Shovel | Broker-to-broker message transfer |
| Quorum Queues | Durable, replicated queue type |
| DLX / DLQ | Handling rejected messages |
| Fake Scanner | Simulates the customer-side processing |
| RustFS / S3 | File storage and archive |

## RabbitMQ Configuration

Configuration files:

```text
config/rabbitmq/
├── rabbitmq.conf
├── enabled_plugins
└── certs/
```

RabbitMQ uses AMQPS on TCP port `5671`.

The management UI is accessible through Caddy:

```text
https://rabbit.htdom.lan
```

Enabled plugins:

- rabbitmq_management
- rabbitmq_prometheus
- rabbitmq_shovel
- rabbitmq_shovel_management

The RabbitMQ data directory is persisted on the Docker host:

```text
/opt/rabbitmq/data
```

## Shovel Integration

Two Dynamic Shovels connect the local broker with the Cloud broker.

| Shovel | Source | Destination | Purpose |
|---|---|---|---|
| `sac-export-pull` | Cloud `export.out` | Local `dmz_quarantine` | Retrieve export messages |
| `sac-status-push` | Local `dmz_outbound` | Cloud `status.in` | Return processing receipts |

Both use AMQP 0-9-1 and `ack-mode=on-confirm`.

The Cloud broker connection is configured through `CLOUD_URI`.

Shovel status:

```bash
docker exec rabbit rabbitmqctl shovel_status
```

## Message Flow

1. The Producer publishes export messages to the Cloud broker.
2. `sac-export-pull` transfers messages to `dmz_quarantine`.
3. The Fake Scanner processes the messages and releases them.
4. The Consumer processes the released messages.
5. Receipts are published to `dmz_outbound`.
6. `sac-status-push` transfers receipts to Cloud `status.in`.
7. The Cleanup Worker processes the receipts and archives the S3 objects.

## Useful Commands

```bash
# RabbitMQ listeners
docker exec rabbit rabbitmq-diagnostics listeners

# Enabled plugins
docker exec rabbit rabbitmq-plugins list -e

# Queues
docker exec rabbit rabbitmqctl list_queues name type messages

# Exchanges
docker exec rabbit rabbitmqctl list_exchanges name type

# Shovel status
docker exec rabbit rabbitmqctl shovel_status

# Container logs
docker compose logs -f rabbit
```

## Important Notes

- RabbitMQ messages contain metadata and S3 object references, not the actual files.
- Shovels transfer messages between brokers; they do not transfer S3 objects.
- `on-confirm` provides reliable transfer with possible duplicate delivery.
- Consumers should therefore process messages idempotently.
- Credentials and private keys must remain outside Git.
- The local broker is a Home-Lab simulation of the DMZ-side integration.
