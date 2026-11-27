package db

import _ "embed"

// SchemaSQL holds the PostgreSQL DDL for automatic startup migrations.
//
//go:embed schema.sql
var SchemaSQL string
