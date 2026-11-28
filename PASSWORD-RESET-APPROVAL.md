# Validation des réinitialisations de mot de passe

Le parcours d’application met les demandes en attente. Le super administrateur, un secrétaire ou un coordinateur peut appeler le membre, vérifier son identité, puis approuver la demande. Seule l’approbation déclenche l’envoi du lien.

La protection complète dépend du hook Auth **Send Email** : il bloque aussi les demandes qui tenteraient d’appeler directement l’API publique de récupération Supabase. Sans ce hook activé, l’approbation dans l’application ne constitue pas un verrou de sécurité.

## Mise en service

1. Si le schéma principal (notamment `assembly_memberships` et `app_sync_records`) est déjà installé, copier le contenu de [`password-reset-approval.sql`](./password-reset-approval.sql) dans le SQL Editor du projet Supabase et l’exécuter. Ce script de mise à jour peut être relancé sans rejouer tout `supabase-schema.sql`.
2. Créer et vérifier un domaine d’envoi chez Resend.
3. Configurer les secrets des Edge Functions :

   ```text
   ASSEMBLY_ID=<identifiant de l’assemblée>
   APP_SITE_URL=https://<domaine-de-l-application>
   RESEND_API_KEY=<clé Resend>
   AUTH_EMAIL_FROM=Assemblée <no-reply@<domaine-vérifié>>
   SEND_EMAIL_HOOK_SECRET=v1,whsec_<secret généré par Supabase Auth Hooks>
   ```

   Ne pas placer ces valeurs dans le code ou dans le navigateur. `SUPABASE_URL`, `SUPABASE_ANON_KEY` et `SUPABASE_SERVICE_ROLE_KEY` sont fournis aux Edge Functions par Supabase.

4. Déployer les fonctions depuis la racine du projet :

   ```text
   supabase functions deploy request-password-reset --no-verify-jwt
   supabase functions deploy review-password-reset
   supabase functions deploy auth-send-email --no-verify-jwt
   ```

5. Dans Supabase Dashboard → **Authentication → Hooks → Send Email**, activer le hook et indiquer :

   ```text
   https://<project-ref>.supabase.co/functions/v1/auth-send-email
   ```

   Utiliser le même secret que `SEND_EMAIL_HOOK_SECRET`. Ce hook remplace l’envoi SMTP d’Auth : Resend enverra aussi les confirmations d’inscription et les autres courriels Auth pris en charge.

6. Dans **Authentication → URL Configuration**, autoriser l’URL de connexion de l’application, notamment :

   ```text
   https://<domaine-de-l-application>/connexion.html
   https://<domaine-de-l-application>/connexion.html?type=recovery
   ```

Le SQL seul installe la table et les fonctions de base de données. Il ne déploie pas les trois Edge Functions et n’active pas le hook Auth; ces étapes sont nécessaires pour que le parcours fonctionne de bout en bout.

## Vérification

1. Depuis « Mot de passe oublié ? », soumettre une adresse de membre. La page doit confirmer la transmission pour vérification, sans envoyer de courriel.
2. Vérifier que le super administrateur, un secrétaire ou un coordinateur voit la demande dans **Gestion des accès**.
3. Après avoir appelé le membre, approuver la demande. Le lien doit être envoyé à l’adresse associée au compte.
4. Le lien doit ouvrir « Choisir un nouveau mot de passe ». Le changement n’est effectif qu’après confirmation puis validation de ce formulaire.
5. Sans demande approuvée, une récupération directe auprès de Supabase doit être bloquée par le hook et ne doit envoyer aucun lien.
