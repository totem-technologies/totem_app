// Catalog-only copy of the recommended Keepers from
// packages/totem_app/lib/features/messages/mocks/message_mocks.dart, the only
// part of that file the main-tab Messages UI uses.
// Keep it in sync with the app.

/// Recommended keepers shown in the empty-state of [MessagesScreen].
typedef MockRecommendedKeeper = ({String name, String seed});

const mockRecommendedKeepers = <MockRecommendedKeeper>[
  (name: 'James Moreau', seed: 'james-moreau'),
  (name: 'Sofia Reyes', seed: 'sofia-reyes'),
  (name: 'Lena Fischer', seed: 'lena-fischer'),
  (name: 'Omar Khalil', seed: 'omar-khalil'),
  (name: 'Dr. Aisha Patel', seed: 'aisha-patel'),
];
