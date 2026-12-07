// ignore_for_file: public_member_api_docs, sort_constructors_first

import 'package:equatable/equatable.dart';
import 'package:privacy_gui/page/instant_topology/_instant_topology.dart';

class InstantTopologyState extends Equatable {
  final RouterTreeNode root;

  const InstantTopologyState({
    required this.root,
  });

  /// The tree defines no `==`, so two states are equal only when they hold
  /// the same tree.
  @override
  List<Object?> get props => [root];

  InstantTopologyState copyWith({
    RouterTreeNode? root,
  }) {
    return InstantTopologyState(
      root: root ?? this.root,
    );
  }
}
