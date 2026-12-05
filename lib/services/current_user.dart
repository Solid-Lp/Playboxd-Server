import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Nome e avatar de quem está logado. Avisa as telas quando mudam,
// para o avatar do topo da Home/Biblioteca atualizar na hora.
class CurrentUser extends ChangeNotifier {
  static final CurrentUser _instance = CurrentUser._internal();
  factory CurrentUser() => _instance;
  CurrentUser._internal();

  int? _id;
  String _username = '';
  String? _avatarColor;
  bool _profilePublic = true;

  // id da conta no servidor (null antes do primeiro login nesta versão)
  int? get id => _id;
  String get username => _username;
  String? get avatarColor => _avatarColor;
  // false: outros jogadores veem só nome e avatar no perfil
  bool get profilePublic => _profilePublic;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _username = prefs.getString('username') ?? '';
    _id = prefs.getInt('user_id');
    _avatarColor = prefs.getString('avatar_color');
    _profilePublic = prefs.getBool('profile_public') ?? true;
    notifyListeners();
  }

  // Salva os dados do usuário vindos do servidor (campo 'user' das respostas)
  Future<void> setFromServer(Map<String, dynamic> user) async {
    await setId(user['id'] is int ? user['id'] : null);
    await update(username: user['username']);
    await setAvatarColor(user['avatar_color']);
    await setProfilePublic(user['profile_public'] != false);
  }

  Future<void> setId(int? id) async {
    if (id == null) return;
    _id = id;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('user_id', id);
  }

  // A review é do usuário logado? (usa is_mine do servidor ou compara o id)
  bool isMine(Map review) {
    if (review['is_mine'] == true) return true;
    return _id != null && review['user_id'] == _id;
  }

  Future<void> update({String? username}) async {
    if (username == null) return;
    _username = username;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('username', username);
    notifyListeners();
  }

  // null volta para a inicial no estilo padrão
  Future<void> setAvatarColor(String? color) async {
    _avatarColor = color;
    final prefs = await SharedPreferences.getInstance();
    if (color == null) {
      await prefs.remove('avatar_color');
    } else {
      await prefs.setString('avatar_color', color);
    }
    notifyListeners();
  }

  Future<void> setProfilePublic(bool value) async {
    _profilePublic = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('profile_public', value);
    notifyListeners();
  }

  void clear() {
    _id = null;
    SharedPreferences.getInstance().then((p) => p.remove('user_id'));
    _username = '';
    _avatarColor = null;
    _profilePublic = true;
    notifyListeners();
  }
}
