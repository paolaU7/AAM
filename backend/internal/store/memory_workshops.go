package store

import (
	"context"
	"sort"
	"time"

	"github.com/aam/backend/internal/domain"
)

func (m *MemoryStore) courseGroupsLocked(courseID string) []domain.WorkshopGroup {
	out := make([]domain.WorkshopGroup, 0)
	for _, g := range m.workshopGroups {
		if g.CourseID == courseID {
			cp := g
			cp.StudentCount = 0
			for _, st := range m.students {
				if st.IsActive && st.WorkshopGroupID != nil && *st.WorkshopGroupID == g.ID {
					cp.StudentCount++
				}
			}
			out = append(out, cp)
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].Label < out[j].Label })
	return out
}

func (m *MemoryStore) ListWorkshopGroups(_ context.Context, courseID string) ([]domain.WorkshopGroup, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	if _, ok := m.courses[courseID]; !ok {
		return nil, domain.NewError(404, "Curso no encontrado.")
	}
	return m.courseGroupsLocked(courseID), nil
}

func (m *MemoryStore) CreateWorkshopGroup(_ context.Context, courseID string) (domain.WorkshopGroup, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if _, ok := m.courses[courseID]; !ok {
		return domain.WorkshopGroup{}, domain.NewError(404, "Curso no encontrado.")
	}
	label, err := domain.NextWorkshopLabel(len(m.courseGroupsLocked(courseID)))
	if err != nil {
		return domain.WorkshopGroup{}, err
	}
	g := domain.WorkshopGroup{ID: domain.GenerateUUID(), CourseID: courseID, Label: label,
		Name: domain.WorkshopGroupName(label), CreatedAt: time.Now().UTC()}
	m.workshopGroups[g.ID] = g
	return g, nil
}

func (m *MemoryStore) DeleteWorkshopGroup(_ context.Context, groupID string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	g, ok := m.workshopGroups[groupID]
	if !ok {
		return domain.NewError(404, "Grupo de taller no encontrado.")
	}
	groups := m.courseGroupsLocked(g.CourseID)
	if last := groups[len(groups)-1]; last.ID != groupID {
		return domain.Errorf(409, "Para mantener las letras en orden, solo se puede eliminar el último grupo (%s).", last.Name)
	}
	for id, st := range m.students {
		if st.WorkshopGroupID != nil && *st.WorkshopGroupID == groupID {
			st.WorkshopGroupID, st.WorkshopGroupName = nil, ""
			m.students[id] = st
		}
	}
	delete(m.workshopGroups, groupID)
	return nil
}

func (m *MemoryStore) SetStudentWorkshopGroup(_ context.Context, studentID, groupID string) (domain.Student, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	st, ok := m.students[studentID]
	if !ok {
		return domain.Student{}, domain.NewError(404, "Alumno no encontrado.")
	}
	if groupID == "" {
		st.WorkshopGroupID, st.WorkshopGroupName = nil, ""
	} else {
		g, ok := m.workshopGroups[groupID]
		if !ok {
			return domain.Student{}, domain.NewError(400, "El grupo de taller no existe.")
		}
		if g.CourseID != st.CourseID {
			return domain.Student{}, domain.NewError(400, "El grupo de taller pertenece a otro curso.")
		}
		id := g.ID
		st.WorkshopGroupID, st.WorkshopGroupName = &id, g.Name
	}
	m.students[studentID] = st
	return st, nil
}
