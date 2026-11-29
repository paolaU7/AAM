// aam-migrate aplica de forma controlada las migraciones SQL de la base Supabase.
//
//	go run ./cmd/aam-migrate status             muestra aplicadas y pendientes
//	go run ./cmd/aam-migrate -dry-run up        ensaya las pendientes y deshace todo (ROLLBACK)
//	go run ./cmd/aam-migrate up                 aplica las pendientes
//	go run ./cmd/aam-migrate down <versión>     revierte una migración aplicada
//
// Cada migración corre en su propia transacción: si algo falla, no queda nada a medias.
// Las aplicadas se registran en aam_schema_migrations. Hacé un backup antes de aplicar
// migraciones destructivas.
package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"log"
	"os"
	"path/filepath"
	"sort"
	"strings"

	"github.com/aam/backend/internal/config"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

const trackingDDL = `CREATE TABLE IF NOT EXISTS aam_schema_migrations (
	version    TEXT PRIMARY KEY,
	applied_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
)`

func main() {
	dir := flag.String("dir", defaultDir(), "carpeta con los archivos <versión>.up.sql / .down.sql")
	dryRun := flag.Bool("dry-run", false, "ejecuta dentro de una transacción y la deshace al final")
	flag.Usage = func() {
		fmt.Fprintln(os.Stderr, "uso: aam-migrate [-dir carpeta] [-dry-run] status | up | down <versión>")
		flag.PrintDefaults()
	}
	flag.Parse()
	if flag.NArg() == 0 {
		flag.Usage()
		os.Exit(2)
	}

	ctx := context.Background()
	pool, err := pgxpool.New(ctx, config.Load().DatabaseURL)
	if err != nil {
		log.Fatal(err)
	}
	defer pool.Close()
	if _, err := pool.Exec(ctx, trackingDDL); err != nil {
		log.Fatal(err)
	}

	versions, err := listVersions(*dir)
	if err != nil {
		log.Fatal(err)
	}
	applied, err := appliedVersions(ctx, pool)
	if err != nil {
		log.Fatal(err)
	}

	switch flag.Arg(0) {
	case "status":
		for _, v := range versions {
			state := "pendiente"
			if applied[v] {
				state = "aplicada"
			}
			fmt.Printf("%-40s %s\n", v, state)
		}
	case "up":
		pending := 0
		for _, v := range versions {
			if applied[v] {
				continue
			}
			pending++
			if err := run(ctx, pool, filepath.Join(*dir, v+".up.sql"), v, true, *dryRun); err != nil {
				log.Fatalf("%s: %v", v, err)
			}
		}
		if pending == 0 {
			fmt.Println("No hay migraciones pendientes.")
		}
	case "down":
		v := flag.Arg(1)
		if v == "" || !applied[v] {
			log.Fatalf("indicá una versión aplicada (ver 'status'): %q", v)
		}
		if err := run(ctx, pool, filepath.Join(*dir, v+".down.sql"), v, false, *dryRun); err != nil {
			log.Fatalf("%s: %v", v, err)
		}
	default:
		flag.Usage()
		os.Exit(2)
	}
}

func defaultDir() string {
	for _, d := range []string{"migrations/supabase", "backend/migrations/supabase"} {
		if st, err := os.Stat(d); err == nil && st.IsDir() {
			return d
		}
	}
	return "migrations/supabase"
}

func listVersions(dir string) ([]string, error) {
	files, err := filepath.Glob(filepath.Join(dir, "*.up.sql"))
	if err != nil {
		return nil, err
	}
	out := make([]string, 0, len(files))
	for _, f := range files {
		out = append(out, strings.TrimSuffix(filepath.Base(f), ".up.sql"))
	}
	sort.Strings(out)
	return out, nil
}

func appliedVersions(ctx context.Context, pool *pgxpool.Pool) (map[string]bool, error) {
	rows, err := pool.Query(ctx, `SELECT version FROM aam_schema_migrations`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := map[string]bool{}
	for rows.Next() {
		var v string
		if err := rows.Scan(&v); err != nil {
			return nil, err
		}
		out[v] = true
	}
	return out, rows.Err()
}

var errDryRun = errors.New("dry-run")

func run(ctx context.Context, pool *pgxpool.Pool, file, version string, up, dryRun bool) error {
	sql, err := os.ReadFile(file)
	if err != nil {
		return err
	}
	verb := map[bool]string{true: "aplicando", false: "revirtiendo"}[up]
	if dryRun {
		verb = "ensayando (" + verb + ")"
	}
	fmt.Printf("%s %s ...\n", verb, version)
	err = pgx.BeginFunc(ctx, pool, func(tx pgx.Tx) error {
		if _, err := tx.Exec(ctx, string(sql)); err != nil {
			return err
		}
		if up {
			if _, err := tx.Exec(ctx, `INSERT INTO aam_schema_migrations (version) VALUES ($1)`, version); err != nil {
				return err
			}
		} else if _, err := tx.Exec(ctx, `DELETE FROM aam_schema_migrations WHERE version = $1`, version); err != nil {
			return err
		}
		if dryRun {
			return errDryRun // BeginFunc hace ROLLBACK
		}
		return nil
	})
	if errors.Is(err, errDryRun) {
		fmt.Println("  OK (ensayo: cambios deshechos)")
		return nil
	}
	if err != nil {
		return err
	}
	fmt.Println("  OK")
	return nil
}
