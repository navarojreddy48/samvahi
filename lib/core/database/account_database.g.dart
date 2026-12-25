// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'account_database.dart';

// ignore_for_file: type=lint
class $AccountInfoTable extends AccountInfo
    with TableInfo<$AccountInfoTable, AccountInfoData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AccountInfoTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [name, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'account_info';
  @override
  VerificationContext validateIntegrity(
    Insertable<AccountInfoData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {name};
  @override
  AccountInfoData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AccountInfoData(
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $AccountInfoTable createAlias(String alias) {
    return $AccountInfoTable(attachedDatabase, alias);
  }
}

class AccountInfoData extends DataClass implements Insertable<AccountInfoData> {
  final String name;
  final String value;
  const AccountInfoData({required this.name, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['name'] = Variable<String>(name);
    map['value'] = Variable<String>(value);
    return map;
  }

  AccountInfoCompanion toCompanion(bool nullToAbsent) {
    return AccountInfoCompanion(name: Value(name), value: Value(value));
  }

  factory AccountInfoData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AccountInfoData(
      name: serializer.fromJson<String>(json['name']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'name': serializer.toJson<String>(name),
      'value': serializer.toJson<String>(value),
    };
  }

  AccountInfoData copyWith({String? name, String? value}) =>
      AccountInfoData(name: name ?? this.name, value: value ?? this.value);
  AccountInfoData copyWithCompanion(AccountInfoCompanion data) {
    return AccountInfoData(
      name: data.name.present ? data.name.value : this.name,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AccountInfoData(')
          ..write('name: $name, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(name, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AccountInfoData &&
          other.name == this.name &&
          other.value == this.value);
}

class AccountInfoCompanion extends UpdateCompanion<AccountInfoData> {
  final Value<String> name;
  final Value<String> value;
  final Value<int> rowid;
  const AccountInfoCompanion({
    this.name = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AccountInfoCompanion.insert({
    required String name,
    required String value,
    this.rowid = const Value.absent(),
  }) : name = Value(name),
       value = Value(value);
  static Insertable<AccountInfoData> custom({
    Expression<String>? name,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (name != null) 'name': name,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AccountInfoCompanion copyWith({
    Value<String>? name,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return AccountInfoCompanion(
      name: name ?? this.name,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AccountInfoCompanion(')
          ..write('name: $name, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $OutboxTable extends Outbox with TableInfo<$OutboxTable, OutboxData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $OutboxTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _opIdMeta = const VerificationMeta('opId');
  @override
  late final GeneratedColumn<String> opId = GeneratedColumn<String>(
    'op_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _accountIdMeta = const VerificationMeta(
    'accountId',
  );
  @override
  late final GeneratedColumn<String> accountId = GeneratedColumn<String>(
    'account_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _scopeIdMeta = const VerificationMeta(
    'scopeId',
  );
  @override
  late final GeneratedColumn<String> scopeId = GeneratedColumn<String>(
    'scope_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _actionMeta = const VerificationMeta('action');
  @override
  late final GeneratedColumn<String> action = GeneratedColumn<String>(
    'action',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contentMeta = const VerificationMeta(
    'content',
  );
  @override
  late final GeneratedColumn<String> content = GeneratedColumn<String>(
    'content',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _entityVersionMeta = const VerificationMeta(
    'entityVersion',
  );
  @override
  late final GeneratedColumn<int> entityVersion = GeneratedColumn<int>(
    'entity_version',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stateMeta = const VerificationMeta('state');
  @override
  late final GeneratedColumn<String> state = GeneratedColumn<String>(
    'state',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (state IN (\'waiting\',\'sending\',\'failed\',\'needsReview\',\'synced\'))',
  );
  static const VerificationMeta _triesMeta = const VerificationMeta('tries');
  @override
  late final GeneratedColumn<int> tries = GeneratedColumn<int>(
    'tries',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _serverErrorsMeta = const VerificationMeta(
    'serverErrors',
  );
  @override
  late final GeneratedColumn<int> serverErrors = GeneratedColumn<int>(
    'server_errors',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _retryAtMeta = const VerificationMeta(
    'retryAt',
  );
  @override
  late final GeneratedColumn<int> retryAt = GeneratedColumn<int>(
    'retry_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _errorCodeMeta = const VerificationMeta(
    'errorCode',
  );
  @override
  late final GeneratedColumn<String> errorCode = GeneratedColumn<String>(
    'error_code',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    opId,
    accountId,
    scopeId,
    action,
    content,
    entityVersion,
    createdAt,
    state,
    tries,
    serverErrors,
    retryAt,
    errorCode,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'outbox';
  @override
  VerificationContext validateIntegrity(
    Insertable<OutboxData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('op_id')) {
      context.handle(
        _opIdMeta,
        opId.isAcceptableOrUnknown(data['op_id']!, _opIdMeta),
      );
    } else if (isInserting) {
      context.missing(_opIdMeta);
    }
    if (data.containsKey('account_id')) {
      context.handle(
        _accountIdMeta,
        accountId.isAcceptableOrUnknown(data['account_id']!, _accountIdMeta),
      );
    } else if (isInserting) {
      context.missing(_accountIdMeta);
    }
    if (data.containsKey('scope_id')) {
      context.handle(
        _scopeIdMeta,
        scopeId.isAcceptableOrUnknown(data['scope_id']!, _scopeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_scopeIdMeta);
    }
    if (data.containsKey('action')) {
      context.handle(
        _actionMeta,
        action.isAcceptableOrUnknown(data['action']!, _actionMeta),
      );
    } else if (isInserting) {
      context.missing(_actionMeta);
    }
    if (data.containsKey('content')) {
      context.handle(
        _contentMeta,
        content.isAcceptableOrUnknown(data['content']!, _contentMeta),
      );
    } else if (isInserting) {
      context.missing(_contentMeta);
    }
    if (data.containsKey('entity_version')) {
      context.handle(
        _entityVersionMeta,
        entityVersion.isAcceptableOrUnknown(
          data['entity_version']!,
          _entityVersionMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('state')) {
      context.handle(
        _stateMeta,
        state.isAcceptableOrUnknown(data['state']!, _stateMeta),
      );
    } else if (isInserting) {
      context.missing(_stateMeta);
    }
    if (data.containsKey('tries')) {
      context.handle(
        _triesMeta,
        tries.isAcceptableOrUnknown(data['tries']!, _triesMeta),
      );
    }
    if (data.containsKey('server_errors')) {
      context.handle(
        _serverErrorsMeta,
        serverErrors.isAcceptableOrUnknown(
          data['server_errors']!,
          _serverErrorsMeta,
        ),
      );
    }
    if (data.containsKey('retry_at')) {
      context.handle(
        _retryAtMeta,
        retryAt.isAcceptableOrUnknown(data['retry_at']!, _retryAtMeta),
      );
    }
    if (data.containsKey('error_code')) {
      context.handle(
        _errorCodeMeta,
        errorCode.isAcceptableOrUnknown(data['error_code']!, _errorCodeMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {opId};
  @override
  OutboxData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return OutboxData(
      opId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}op_id'],
      )!,
      accountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_id'],
      )!,
      scopeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}scope_id'],
      )!,
      action: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}action'],
      )!,
      content: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content'],
      )!,
      entityVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}entity_version'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      state: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}state'],
      )!,
      tries: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}tries'],
      )!,
      serverErrors: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}server_errors'],
      )!,
      retryAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}retry_at'],
      ),
      errorCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}error_code'],
      ),
    );
  }

  @override
  $OutboxTable createAlias(String alias) {
    return $OutboxTable(attachedDatabase, alias);
  }
}

class OutboxData extends DataClass implements Insertable<OutboxData> {
  final String opId;
  final String accountId;
  final String scopeId;
  final String action;
  final String content;
  final int? entityVersion;
  final int createdAt;
  final String state;
  final int tries;
  final int serverErrors;
  final int? retryAt;
  final String? errorCode;
  const OutboxData({
    required this.opId,
    required this.accountId,
    required this.scopeId,
    required this.action,
    required this.content,
    this.entityVersion,
    required this.createdAt,
    required this.state,
    required this.tries,
    required this.serverErrors,
    this.retryAt,
    this.errorCode,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['op_id'] = Variable<String>(opId);
    map['account_id'] = Variable<String>(accountId);
    map['scope_id'] = Variable<String>(scopeId);
    map['action'] = Variable<String>(action);
    map['content'] = Variable<String>(content);
    if (!nullToAbsent || entityVersion != null) {
      map['entity_version'] = Variable<int>(entityVersion);
    }
    map['created_at'] = Variable<int>(createdAt);
    map['state'] = Variable<String>(state);
    map['tries'] = Variable<int>(tries);
    map['server_errors'] = Variable<int>(serverErrors);
    if (!nullToAbsent || retryAt != null) {
      map['retry_at'] = Variable<int>(retryAt);
    }
    if (!nullToAbsent || errorCode != null) {
      map['error_code'] = Variable<String>(errorCode);
    }
    return map;
  }

  OutboxCompanion toCompanion(bool nullToAbsent) {
    return OutboxCompanion(
      opId: Value(opId),
      accountId: Value(accountId),
      scopeId: Value(scopeId),
      action: Value(action),
      content: Value(content),
      entityVersion: entityVersion == null && nullToAbsent
          ? const Value.absent()
          : Value(entityVersion),
      createdAt: Value(createdAt),
      state: Value(state),
      tries: Value(tries),
      serverErrors: Value(serverErrors),
      retryAt: retryAt == null && nullToAbsent
          ? const Value.absent()
          : Value(retryAt),
      errorCode: errorCode == null && nullToAbsent
          ? const Value.absent()
          : Value(errorCode),
    );
  }

  factory OutboxData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return OutboxData(
      opId: serializer.fromJson<String>(json['opId']),
      accountId: serializer.fromJson<String>(json['accountId']),
      scopeId: serializer.fromJson<String>(json['scopeId']),
      action: serializer.fromJson<String>(json['action']),
      content: serializer.fromJson<String>(json['content']),
      entityVersion: serializer.fromJson<int?>(json['entityVersion']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      state: serializer.fromJson<String>(json['state']),
      tries: serializer.fromJson<int>(json['tries']),
      serverErrors: serializer.fromJson<int>(json['serverErrors']),
      retryAt: serializer.fromJson<int?>(json['retryAt']),
      errorCode: serializer.fromJson<String?>(json['errorCode']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'opId': serializer.toJson<String>(opId),
      'accountId': serializer.toJson<String>(accountId),
      'scopeId': serializer.toJson<String>(scopeId),
      'action': serializer.toJson<String>(action),
      'content': serializer.toJson<String>(content),
      'entityVersion': serializer.toJson<int?>(entityVersion),
      'createdAt': serializer.toJson<int>(createdAt),
      'state': serializer.toJson<String>(state),
      'tries': serializer.toJson<int>(tries),
      'serverErrors': serializer.toJson<int>(serverErrors),
      'retryAt': serializer.toJson<int?>(retryAt),
      'errorCode': serializer.toJson<String?>(errorCode),
    };
  }

  OutboxData copyWith({
    String? opId,
    String? accountId,
    String? scopeId,
    String? action,
    String? content,
    Value<int?> entityVersion = const Value.absent(),
    int? createdAt,
    String? state,
    int? tries,
    int? serverErrors,
    Value<int?> retryAt = const Value.absent(),
    Value<String?> errorCode = const Value.absent(),
  }) => OutboxData(
    opId: opId ?? this.opId,
    accountId: accountId ?? this.accountId,
    scopeId: scopeId ?? this.scopeId,
    action: action ?? this.action,
    content: content ?? this.content,
    entityVersion: entityVersion.present
        ? entityVersion.value
        : this.entityVersion,
    createdAt: createdAt ?? this.createdAt,
    state: state ?? this.state,
    tries: tries ?? this.tries,
    serverErrors: serverErrors ?? this.serverErrors,
    retryAt: retryAt.present ? retryAt.value : this.retryAt,
    errorCode: errorCode.present ? errorCode.value : this.errorCode,
  );
  OutboxData copyWithCompanion(OutboxCompanion data) {
    return OutboxData(
      opId: data.opId.present ? data.opId.value : this.opId,
      accountId: data.accountId.present ? data.accountId.value : this.accountId,
      scopeId: data.scopeId.present ? data.scopeId.value : this.scopeId,
      action: data.action.present ? data.action.value : this.action,
      content: data.content.present ? data.content.value : this.content,
      entityVersion: data.entityVersion.present
          ? data.entityVersion.value
          : this.entityVersion,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      state: data.state.present ? data.state.value : this.state,
      tries: data.tries.present ? data.tries.value : this.tries,
      serverErrors: data.serverErrors.present
          ? data.serverErrors.value
          : this.serverErrors,
      retryAt: data.retryAt.present ? data.retryAt.value : this.retryAt,
      errorCode: data.errorCode.present ? data.errorCode.value : this.errorCode,
    );
  }

  @override
  String toString() {
    return (StringBuffer('OutboxData(')
          ..write('opId: $opId, ')
          ..write('accountId: $accountId, ')
          ..write('scopeId: $scopeId, ')
          ..write('action: $action, ')
          ..write('content: $content, ')
          ..write('entityVersion: $entityVersion, ')
          ..write('createdAt: $createdAt, ')
          ..write('state: $state, ')
          ..write('tries: $tries, ')
          ..write('serverErrors: $serverErrors, ')
          ..write('retryAt: $retryAt, ')
          ..write('errorCode: $errorCode')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    opId,
    accountId,
    scopeId,
    action,
    content,
    entityVersion,
    createdAt,
    state,
    tries,
    serverErrors,
    retryAt,
    errorCode,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is OutboxData &&
          other.opId == this.opId &&
          other.accountId == this.accountId &&
          other.scopeId == this.scopeId &&
          other.action == this.action &&
          other.content == this.content &&
          other.entityVersion == this.entityVersion &&
          other.createdAt == this.createdAt &&
          other.state == this.state &&
          other.tries == this.tries &&
          other.serverErrors == this.serverErrors &&
          other.retryAt == this.retryAt &&
          other.errorCode == this.errorCode);
}

class OutboxCompanion extends UpdateCompanion<OutboxData> {
  final Value<String> opId;
  final Value<String> accountId;
  final Value<String> scopeId;
  final Value<String> action;
  final Value<String> content;
  final Value<int?> entityVersion;
  final Value<int> createdAt;
  final Value<String> state;
  final Value<int> tries;
  final Value<int> serverErrors;
  final Value<int?> retryAt;
  final Value<String?> errorCode;
  final Value<int> rowid;
  const OutboxCompanion({
    this.opId = const Value.absent(),
    this.accountId = const Value.absent(),
    this.scopeId = const Value.absent(),
    this.action = const Value.absent(),
    this.content = const Value.absent(),
    this.entityVersion = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.state = const Value.absent(),
    this.tries = const Value.absent(),
    this.serverErrors = const Value.absent(),
    this.retryAt = const Value.absent(),
    this.errorCode = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  OutboxCompanion.insert({
    required String opId,
    required String accountId,
    required String scopeId,
    required String action,
    required String content,
    this.entityVersion = const Value.absent(),
    required int createdAt,
    required String state,
    this.tries = const Value.absent(),
    this.serverErrors = const Value.absent(),
    this.retryAt = const Value.absent(),
    this.errorCode = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : opId = Value(opId),
       accountId = Value(accountId),
       scopeId = Value(scopeId),
       action = Value(action),
       content = Value(content),
       createdAt = Value(createdAt),
       state = Value(state);
  static Insertable<OutboxData> custom({
    Expression<String>? opId,
    Expression<String>? accountId,
    Expression<String>? scopeId,
    Expression<String>? action,
    Expression<String>? content,
    Expression<int>? entityVersion,
    Expression<int>? createdAt,
    Expression<String>? state,
    Expression<int>? tries,
    Expression<int>? serverErrors,
    Expression<int>? retryAt,
    Expression<String>? errorCode,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (opId != null) 'op_id': opId,
      if (accountId != null) 'account_id': accountId,
      if (scopeId != null) 'scope_id': scopeId,
      if (action != null) 'action': action,
      if (content != null) 'content': content,
      if (entityVersion != null) 'entity_version': entityVersion,
      if (createdAt != null) 'created_at': createdAt,
      if (state != null) 'state': state,
      if (tries != null) 'tries': tries,
      if (serverErrors != null) 'server_errors': serverErrors,
      if (retryAt != null) 'retry_at': retryAt,
      if (errorCode != null) 'error_code': errorCode,
      if (rowid != null) 'rowid': rowid,
    });
  }

  OutboxCompanion copyWith({
    Value<String>? opId,
    Value<String>? accountId,
    Value<String>? scopeId,
    Value<String>? action,
    Value<String>? content,
    Value<int?>? entityVersion,
    Value<int>? createdAt,
    Value<String>? state,
    Value<int>? tries,
    Value<int>? serverErrors,
    Value<int?>? retryAt,
    Value<String?>? errorCode,
    Value<int>? rowid,
  }) {
    return OutboxCompanion(
      opId: opId ?? this.opId,
      accountId: accountId ?? this.accountId,
      scopeId: scopeId ?? this.scopeId,
      action: action ?? this.action,
      content: content ?? this.content,
      entityVersion: entityVersion ?? this.entityVersion,
      createdAt: createdAt ?? this.createdAt,
      state: state ?? this.state,
      tries: tries ?? this.tries,
      serverErrors: serverErrors ?? this.serverErrors,
      retryAt: retryAt ?? this.retryAt,
      errorCode: errorCode ?? this.errorCode,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (opId.present) {
      map['op_id'] = Variable<String>(opId.value);
    }
    if (accountId.present) {
      map['account_id'] = Variable<String>(accountId.value);
    }
    if (scopeId.present) {
      map['scope_id'] = Variable<String>(scopeId.value);
    }
    if (action.present) {
      map['action'] = Variable<String>(action.value);
    }
    if (content.present) {
      map['content'] = Variable<String>(content.value);
    }
    if (entityVersion.present) {
      map['entity_version'] = Variable<int>(entityVersion.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (state.present) {
      map['state'] = Variable<String>(state.value);
    }
    if (tries.present) {
      map['tries'] = Variable<int>(tries.value);
    }
    if (serverErrors.present) {
      map['server_errors'] = Variable<int>(serverErrors.value);
    }
    if (retryAt.present) {
      map['retry_at'] = Variable<int>(retryAt.value);
    }
    if (errorCode.present) {
      map['error_code'] = Variable<String>(errorCode.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('OutboxCompanion(')
          ..write('opId: $opId, ')
          ..write('accountId: $accountId, ')
          ..write('scopeId: $scopeId, ')
          ..write('action: $action, ')
          ..write('content: $content, ')
          ..write('entityVersion: $entityVersion, ')
          ..write('createdAt: $createdAt, ')
          ..write('state: $state, ')
          ..write('tries: $tries, ')
          ..write('serverErrors: $serverErrors, ')
          ..write('retryAt: $retryAt, ')
          ..write('errorCode: $errorCode, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SavedRecordsTable extends SavedRecords
    with TableInfo<$SavedRecordsTable, SavedRecord> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SavedRecordsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _typeMeta = const VerificationMeta('type');
  @override
  late final GeneratedColumn<String> type = GeneratedColumn<String>(
    'type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _scopeIdMeta = const VerificationMeta(
    'scopeId',
  );
  @override
  late final GeneratedColumn<String> scopeId = GeneratedColumn<String>(
    'scope_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _versionMeta = const VerificationMeta(
    'version',
  );
  @override
  late final GeneratedColumn<int> version = GeneratedColumn<int>(
    'version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contentMeta = const VerificationMeta(
    'content',
  );
  @override
  late final GeneratedColumn<String> content = GeneratedColumn<String>(
    'content',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [type, id, scopeId, version, content];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'saved_records';
  @override
  VerificationContext validateIntegrity(
    Insertable<SavedRecord> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('type')) {
      context.handle(
        _typeMeta,
        type.isAcceptableOrUnknown(data['type']!, _typeMeta),
      );
    } else if (isInserting) {
      context.missing(_typeMeta);
    }
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('scope_id')) {
      context.handle(
        _scopeIdMeta,
        scopeId.isAcceptableOrUnknown(data['scope_id']!, _scopeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_scopeIdMeta);
    }
    if (data.containsKey('version')) {
      context.handle(
        _versionMeta,
        version.isAcceptableOrUnknown(data['version']!, _versionMeta),
      );
    } else if (isInserting) {
      context.missing(_versionMeta);
    }
    if (data.containsKey('content')) {
      context.handle(
        _contentMeta,
        content.isAcceptableOrUnknown(data['content']!, _contentMeta),
      );
    } else if (isInserting) {
      context.missing(_contentMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {type, id};
  @override
  SavedRecord map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SavedRecord(
      type: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}type'],
      )!,
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      scopeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}scope_id'],
      )!,
      version: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}version'],
      )!,
      content: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content'],
      )!,
    );
  }

  @override
  $SavedRecordsTable createAlias(String alias) {
    return $SavedRecordsTable(attachedDatabase, alias);
  }
}

class SavedRecord extends DataClass implements Insertable<SavedRecord> {
  final String type;
  final String id;
  final String scopeId;
  final int version;
  final String content;
  const SavedRecord({
    required this.type,
    required this.id,
    required this.scopeId,
    required this.version,
    required this.content,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['type'] = Variable<String>(type);
    map['id'] = Variable<String>(id);
    map['scope_id'] = Variable<String>(scopeId);
    map['version'] = Variable<int>(version);
    map['content'] = Variable<String>(content);
    return map;
  }

  SavedRecordsCompanion toCompanion(bool nullToAbsent) {
    return SavedRecordsCompanion(
      type: Value(type),
      id: Value(id),
      scopeId: Value(scopeId),
      version: Value(version),
      content: Value(content),
    );
  }

  factory SavedRecord.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SavedRecord(
      type: serializer.fromJson<String>(json['type']),
      id: serializer.fromJson<String>(json['id']),
      scopeId: serializer.fromJson<String>(json['scopeId']),
      version: serializer.fromJson<int>(json['version']),
      content: serializer.fromJson<String>(json['content']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'type': serializer.toJson<String>(type),
      'id': serializer.toJson<String>(id),
      'scopeId': serializer.toJson<String>(scopeId),
      'version': serializer.toJson<int>(version),
      'content': serializer.toJson<String>(content),
    };
  }

  SavedRecord copyWith({
    String? type,
    String? id,
    String? scopeId,
    int? version,
    String? content,
  }) => SavedRecord(
    type: type ?? this.type,
    id: id ?? this.id,
    scopeId: scopeId ?? this.scopeId,
    version: version ?? this.version,
    content: content ?? this.content,
  );
  SavedRecord copyWithCompanion(SavedRecordsCompanion data) {
    return SavedRecord(
      type: data.type.present ? data.type.value : this.type,
      id: data.id.present ? data.id.value : this.id,
      scopeId: data.scopeId.present ? data.scopeId.value : this.scopeId,
      version: data.version.present ? data.version.value : this.version,
      content: data.content.present ? data.content.value : this.content,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SavedRecord(')
          ..write('type: $type, ')
          ..write('id: $id, ')
          ..write('scopeId: $scopeId, ')
          ..write('version: $version, ')
          ..write('content: $content')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(type, id, scopeId, version, content);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SavedRecord &&
          other.type == this.type &&
          other.id == this.id &&
          other.scopeId == this.scopeId &&
          other.version == this.version &&
          other.content == this.content);
}

class SavedRecordsCompanion extends UpdateCompanion<SavedRecord> {
  final Value<String> type;
  final Value<String> id;
  final Value<String> scopeId;
  final Value<int> version;
  final Value<String> content;
  final Value<int> rowid;
  const SavedRecordsCompanion({
    this.type = const Value.absent(),
    this.id = const Value.absent(),
    this.scopeId = const Value.absent(),
    this.version = const Value.absent(),
    this.content = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SavedRecordsCompanion.insert({
    required String type,
    required String id,
    required String scopeId,
    required int version,
    required String content,
    this.rowid = const Value.absent(),
  }) : type = Value(type),
       id = Value(id),
       scopeId = Value(scopeId),
       version = Value(version),
       content = Value(content);
  static Insertable<SavedRecord> custom({
    Expression<String>? type,
    Expression<String>? id,
    Expression<String>? scopeId,
    Expression<int>? version,
    Expression<String>? content,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (type != null) 'type': type,
      if (id != null) 'id': id,
      if (scopeId != null) 'scope_id': scopeId,
      if (version != null) 'version': version,
      if (content != null) 'content': content,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SavedRecordsCompanion copyWith({
    Value<String>? type,
    Value<String>? id,
    Value<String>? scopeId,
    Value<int>? version,
    Value<String>? content,
    Value<int>? rowid,
  }) {
    return SavedRecordsCompanion(
      type: type ?? this.type,
      id: id ?? this.id,
      scopeId: scopeId ?? this.scopeId,
      version: version ?? this.version,
      content: content ?? this.content,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (type.present) {
      map['type'] = Variable<String>(type.value);
    }
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (scopeId.present) {
      map['scope_id'] = Variable<String>(scopeId.value);
    }
    if (version.present) {
      map['version'] = Variable<int>(version.value);
    }
    if (content.present) {
      map['content'] = Variable<String>(content.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SavedRecordsCompanion(')
          ..write('type: $type, ')
          ..write('id: $id, ')
          ..write('scopeId: $scopeId, ')
          ..write('version: $version, ')
          ..write('content: $content, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SyncPositionsTable extends SyncPositions
    with TableInfo<$SyncPositionsTable, SyncPosition> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SyncPositionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _scopeIdMeta = const VerificationMeta(
    'scopeId',
  );
  @override
  late final GeneratedColumn<String> scopeId = GeneratedColumn<String>(
    'scope_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _positionMeta = const VerificationMeta(
    'position',
  );
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
    'position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [scopeId, position];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_positions';
  @override
  VerificationContext validateIntegrity(
    Insertable<SyncPosition> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('scope_id')) {
      context.handle(
        _scopeIdMeta,
        scopeId.isAcceptableOrUnknown(data['scope_id']!, _scopeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_scopeIdMeta);
    }
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    } else if (isInserting) {
      context.missing(_positionMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {scopeId};
  @override
  SyncPosition map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncPosition(
      scopeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}scope_id'],
      )!,
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
    );
  }

  @override
  $SyncPositionsTable createAlias(String alias) {
    return $SyncPositionsTable(attachedDatabase, alias);
  }
}

class SyncPosition extends DataClass implements Insertable<SyncPosition> {
  final String scopeId;
  final int position;
  const SyncPosition({required this.scopeId, required this.position});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['scope_id'] = Variable<String>(scopeId);
    map['position'] = Variable<int>(position);
    return map;
  }

  SyncPositionsCompanion toCompanion(bool nullToAbsent) {
    return SyncPositionsCompanion(
      scopeId: Value(scopeId),
      position: Value(position),
    );
  }

  factory SyncPosition.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncPosition(
      scopeId: serializer.fromJson<String>(json['scopeId']),
      position: serializer.fromJson<int>(json['position']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'scopeId': serializer.toJson<String>(scopeId),
      'position': serializer.toJson<int>(position),
    };
  }

  SyncPosition copyWith({String? scopeId, int? position}) => SyncPosition(
    scopeId: scopeId ?? this.scopeId,
    position: position ?? this.position,
  );
  SyncPosition copyWithCompanion(SyncPositionsCompanion data) {
    return SyncPosition(
      scopeId: data.scopeId.present ? data.scopeId.value : this.scopeId,
      position: data.position.present ? data.position.value : this.position,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncPosition(')
          ..write('scopeId: $scopeId, ')
          ..write('position: $position')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(scopeId, position);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncPosition &&
          other.scopeId == this.scopeId &&
          other.position == this.position);
}

class SyncPositionsCompanion extends UpdateCompanion<SyncPosition> {
  final Value<String> scopeId;
  final Value<int> position;
  final Value<int> rowid;
  const SyncPositionsCompanion({
    this.scopeId = const Value.absent(),
    this.position = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SyncPositionsCompanion.insert({
    required String scopeId,
    required int position,
    this.rowid = const Value.absent(),
  }) : scopeId = Value(scopeId),
       position = Value(position);
  static Insertable<SyncPosition> custom({
    Expression<String>? scopeId,
    Expression<int>? position,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (scopeId != null) 'scope_id': scopeId,
      if (position != null) 'position': position,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SyncPositionsCompanion copyWith({
    Value<String>? scopeId,
    Value<int>? position,
    Value<int>? rowid,
  }) {
    return SyncPositionsCompanion(
      scopeId: scopeId ?? this.scopeId,
      position: position ?? this.position,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (scopeId.present) {
      map['scope_id'] = Variable<String>(scopeId.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncPositionsCompanion(')
          ..write('scopeId: $scopeId, ')
          ..write('position: $position, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AccountDatabase extends GeneratedDatabase {
  _$AccountDatabase(QueryExecutor e) : super(e);
  late final $AccountInfoTable accountInfo = $AccountInfoTable(this);
  late final $OutboxTable outbox = $OutboxTable(this);
  late final $SavedRecordsTable savedRecords = $SavedRecordsTable(this);
  late final $SyncPositionsTable syncPositions = $SyncPositionsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    accountInfo,
    outbox,
    savedRecords,
    syncPositions,
  ];
}
