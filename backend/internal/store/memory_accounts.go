package store

import (
	"context"
	"sort"
	"strings"
	"time"

	"github.com/aam/backend/internal/domain"
	"golang.org/x/crypto/bcrypt"
)

func (m *MemoryStore) accountLocked(u domain.User) domain.Account {
	ids := append([]string{}, m.preceptorCourses[u.ID]...)
	sort.Strings(ids)
	return domain.Account{ID: u.ID, Username: u.Email, FullName: u.FullName, Role: u.Role,
		IsActive: u.IsActive, CourseIDs: ids, CreatedAt: u.CreatedAt}
}

func (m *MemoryStore) usernameTakenLocked(username, exceptID string) bool {
	for _, u := range m.users {
		if u.ID != exceptID && strings.EqualFold(u.Email, username) {
			return true
		}
	}
	return false
}

func (m *MemoryStore) ListAccounts(context.Context) ([]domain.Account, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	out := make([]domain.Account, 0, len(m.users))
	for _, u := range m.users {
		out = append(out, m.accountLocked(u))
	}
	sort.Slice(out, func(i, j int) bool { return out[i].FullName < out[j].FullName })
	return out, nil
}

func (m *MemoryStore) CreateAccount(_ context.Context, in CreateUserInput) (domain.Account, error) {
	hash, err := bcrypt.GenerateFromPassword([]byte(in.Password), bcrypt.MinCost)
	if err != nil {
		return domain.Account{}, err
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.usernameTakenLocked(in.Username, "") {
		return domain.Account{}, domain.NewError(409, "Ya existe una cuenta con ese usuario.")
	}
	u := domain.User{ID: domain.GenerateUUID(), Email: in.Username, PasswordHash: string(hash), FullName: in.FullName,
		Role: in.Role, IsActive: true, CreatedAt: time.Now().UTC()}
	m.users[u.ID] = u
	return m.accountLocked(u), nil
}

func (m *MemoryStore) UpdateAccount(_ context.Context, id string, in UpdateUserInput) (domain.Account, error) {
	var hash string
	if in.Password != "" {
		h, err := bcrypt.GenerateFromPassword([]byte(in.Password), bcrypt.MinCost)
		if err != nil {
			return domain.Account{}, err
		}
		hash = string(h)
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	u, ok := m.users[id]
	if !ok {
		return domain.Account{}, domain.NewError(404, "Cuenta no encontrada.")
	}
	if m.usernameTakenLocked(in.Username, id) {
		return domain.Account{}, domain.NewError(409, "Ya existe una cuenta con ese usuario.")
	}
	u.Email, u.FullName, u.IsActive = in.Username, in.FullName, in.IsActive
	if hash != "" {
		u.PasswordHash = hash
	}
	m.users[id] = u
	return m.accountLocked(u), nil
}

func (m *MemoryStore) DeleteAccount(_ context.Context, id string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if _, ok := m.users[id]; !ok {
		return domain.NewError(404, "Cuenta no encontrada.")
	}
	delete(m.users, id)
	delete(m.preceptorCourses, id)
	return nil
}

func (m *MemoryStore) SetPreceptorCourses(_ context.Context, preceptorID string, courseIDs []string) (domain.Account, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	u, ok := m.users[preceptorID]
	if !ok {
		return domain.Account{}, domain.NewError(404, "Cuenta no encontrada.")
	}
	if u.Role != domain.RoleOperator {
		return domain.Account{}, domain.NewError(400, "Solo se pueden asignar cursos a cuentas de preceptor.")
	}
	for _, cid := range courseIDs {
		c, ok := m.courses[cid]
		if !ok {
			return domain.Account{}, domain.NewError(400, "Uno de los cursos seleccionados no existe.")
		}
		for otherID, list := range m.preceptorCourses {
			if otherID == preceptorID {
				continue
			}
			for _, x := range list {
				if x == cid {
					return domain.Account{}, domain.Errorf(409, "El curso %s ya está asignado a %s. Quitáselo primero.", c.Name, m.users[otherID].FullName)
				}
			}
		}
	}
	m.preceptorCourses[preceptorID] = append([]string{}, courseIDs...)
	return m.accountLocked(u), nil
}
