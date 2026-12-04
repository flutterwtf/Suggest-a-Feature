import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suggest_a_feature/src/presentation/di/injector.dart';
import 'package:suggest_a_feature/src/presentation/pages/suggestion/suggestion_state_manager.dart';
import 'package:suggest_a_feature/suggest_a_feature.dart';

Comment _comment(String id, int day) => Comment(
  id: id,
  suggestionId: '1',
  author: const SuggestionAuthor(id: 'admin', username: 'Admin'),
  isAnonymous: false,
  text: 'Comment $id',
  creationTime: DateTime(2026, 1, day),
  isFromAdmin: true,
);

class _FakeDataSource implements SuggestionsDataSource {
  final suggestion = Suggestion(
    id: '1',
    title: 'Dark mode',
    authorId: 'author',
    isAnonymous: false,
    creationTime: DateTime(2026),
    status: SuggestionStatus.requests,
  );
  final List<Comment> comments = [_comment('a', 1), _comment('b', 2)];

  @override
  String get userId => 'user';

  @override
  Future<List<Suggestion>> getAllSuggestions() async => [suggestion];

  // Like a real backend, a fetched suggestion carries no comments.
  @override
  Future<Suggestion> getSuggestionById(String suggestionId) async => suggestion;

  @override
  Future<List<Comment>> getAllComments(String suggestionId) async => [
    ...comments,
  ];

  @override
  Future<void> deleteCommentById(String commentId) async =>
      comments.removeWhere((c) => c.id == commentId);

  @override
  Future<void> upvote(String suggestionId) async {}

  @override
  Future<void> addNotifyToUpdateUser(String suggestionId) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final dataSource = _FakeDataSource();
  late SuggestionStateManager manager;

  setUp(
    () => i.init(
      theme: SuggestionsTheme.initial(),
      userId: 'user',
      suggestionsDataSource: dataSource,
      locale: 'en',
    ),
  );

  Future<void> pumpManager(WidgetTester tester) async {
    await i.suggestionRepository.initSuggestions();
    await tester.pumpWidget(
      SuggestionManager(
        suggestion: dataSource.suggestion,
        onGetUserById: (_) async => null,
        child: Builder(
          builder: (context) {
            manager = SuggestionManager.of(context);
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  List<String> shownCommentIds() =>
      manager.state.suggestion.comments.map((c) => c.id).toList();

  List<String> cachedCommentIds() => i
      .suggestionRepository
      .suggestions
      .single
      .comments
      .map((c) => c.id)
      .toList();

  Future<void> deleteComment(WidgetTester tester, String id) async {
    manager.openDeletingCommentConfirmation(id);
    await manager.deleteComment();
    await tester.pumpAndSettle();
  }

  testWidgets('deleting a comment removes it from the cached suggestion', (
    tester,
  ) async {
    await pumpManager(tester);
    expect(cachedCommentIds(), ['b', 'a']);

    await deleteComment(tester, 'a');

    expect(shownCommentIds(), ['b']);
    expect(cachedCommentIds(), ['b']);
  });

  testWidgets('a deleted comment does not come back after voting', (
    tester,
  ) async {
    dataSource.comments
      ..clear()
      ..addAll([_comment('a', 1), _comment('b', 2)]);
    await pumpManager(tester);

    await deleteComment(tester, 'a');
    manager.vote();
    await tester.pumpAndSettle();

    expect(shownCommentIds(), ['b']);
  });

  testWidgets(
    'a deleted comment does not come back after turning on notifications',
    (tester) async {
      dataSource.comments
        ..clear()
        ..addAll([_comment('a', 1), _comment('b', 2)]);
      await pumpManager(tester);

      await deleteComment(tester, 'b');
      await manager.changeNotification(isNotificationOn: true);
      await tester.pumpAndSettle();

      expect(shownCommentIds(), ['a']);
    },
  );
}
