type RecoveryAuth = {
  admin: {
    getUserById(id: string): Promise<{
      data: { user: { email?: string } | null };
      error: Error | null;
    }>;
  };
  resetPasswordForEmail(
    email: string,
    options: { redirectTo: string },
  ): Promise<{ error: Error | null }>;
};

export async function sendPasswordRecovery(
  auth: RecoveryAuth,
  userId: string,
  redirectTo: string,
): Promise<void> {
  const { data, error } = await auth.admin.getUserById(userId);
  if (error) throw error;
  if (!data.user?.email) throw new Error("User email not found");
  const result = await auth.resetPasswordForEmail(data.user.email, {
    redirectTo,
  });
  if (result.error) throw result.error;
}
