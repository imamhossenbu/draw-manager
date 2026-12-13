'use client';

import { useState } from 'react';
import { useQueryClient } from '@tanstack/react-query';
import { Lock, Plus, ShieldCheck } from 'lucide-react';
import { Button, ConfirmDialog, EmptyState, StatusBadge, useToast } from '@/components/ui';
import { useAdmin } from '@/features/auth/use-admin';
import { bnDigits } from '@/lib/format';
import { PERMISSIONS } from '@/lib/permissions';
import { deleteRole, type Role, type TeamMember } from './api';
import { RoleEditor } from './role-editor';
import { canDeleteRole, canEditRole } from './rules';

const LABEL = Object.fromEntries(PERMISSIONS.map((p) => [p.key, p.label]));

export function RolesTab({ roles, team }: { roles: Role[]; team: TeamMember[] }) {
  const { admin } = useAdmin();
  const qc = useQueryClient();
  const toast = useToast();
  const [editing, setEditing] = useState<Role | undefined>();
  const [editorOpen, setEditorOpen] = useState(false);
  const [deleting, setDeleting] = useState<Role | null>(null);
  const [delOpen, setDelOpen] = useState(false);
  if (!admin) return null;
  const myRoleId = team.find((m) => m.user_id === admin.user_id)?.role_id;

  return (
    <>
      <div className="mb-3 flex justify-end">
        <Button
          icon={Plus}
          onClick={() => {
            setEditing(undefined);
            setEditorOpen(true);
          }}
        >
          নতুন রোল
        </Button>
      </div>
      {roles.length === 0 ? (
        <EmptyState icon={ShieldCheck} title="এখনো কোনো রোল নেই" />
      ) : (
        <ul className="space-y-3">
          {roles.map((r) => (
            <li key={r.id} className="rounded-xl border border-line bg-white p-4">
              <div className="flex flex-wrap items-start justify-between gap-3">
                <div className="min-w-0">
                  <p className="flex flex-wrap items-center gap-2 font-semibold text-ink">
                    {r.name}
                    {r.is_locked && (
                      <StatusBadge tone="gray">
                        <Lock className="mr-1 inline size-3" aria-hidden />
                        লক করা
                      </StatusBadge>
                    )}
                  </p>
                  {r.description && <p className="mt-0.5 text-sm text-muted">{r.description}</p>}
                  <p className="mt-1 text-[13px] text-soft">{bnDigits(r.admin_count)} জন অ্যাডমিন</p>
                </div>
                <span className="flex gap-2">
                  {canEditRole(admin, r, myRoleId) && (
                    <Button
                      size="sm"
                      variant="secondary"
                      aria-label={`সম্পাদনা: ${r.name}`}
                      onClick={() => {
                        setEditing(r);
                        setEditorOpen(true);
                      }}
                    >
                      সম্পাদনা
                    </Button>
                  )}
                  {canDeleteRole(admin, r, myRoleId) && (
                    <Button
                      size="sm"
                      variant="ghost"
                      className="text-bad"
                      aria-label={`মুছুন: ${r.name}`}
                      onClick={() => {
                        setDeleting(r);
                        setDelOpen(true);
                      }}
                    >
                      মুছুন
                    </Button>
                  )}
                </span>
              </div>
              <p className="mt-3 flex flex-wrap gap-1.5">
                {r.is_locked ? (
                  <span className="rounded-full bg-band px-2.5 py-1 text-[13px] text-teal-dark">সব অনুমতি</span>
                ) : r.permissions.length === 0 ? (
                  <span className="text-[13px] text-soft">কোনো অনুমতি নেই</span>
                ) : (
                  r.permissions.map((p) => (
                    <span key={p} className="rounded-full bg-band px-2.5 py-1 text-[13px] text-teal-dark">
                      {LABEL[p] ?? p}
                    </span>
                  ))
                )}
              </p>
            </li>
          ))}
        </ul>
      )}
      <RoleEditor open={editorOpen} onClose={() => setEditorOpen(false)} role={editing} roles={roles} />
      <ConfirmDialog
        open={delOpen}
        title={deleting ? `'${deleting.name}' রোল মুছবেন?` : ''}
        body="রোলটা চিরতরে মুছে যাবে। এই রোলে কোনো অ্যাডমিন থাকলে আগে তাঁদের রোল বদলাতে হবে।"
        confirmLabel="মুছুন"
        tone="danger"
        typeToConfirm={deleting?.name}
        onConfirm={async () => {
          await deleteRole(deleting!.id);
          await qc.invalidateQueries({ queryKey: ['team'] });
          toast.success('রোল মোছা হয়েছে');
        }}
        onClose={() => setDelOpen(false)}
      />
    </>
  );
}
