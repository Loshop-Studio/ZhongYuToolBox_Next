'use strict';

/**
 * 个人信息（Node/JS 版），布局对齐旧版 EVC 插件：
 * - AppBar 编辑/保存/刷新；
 * - 顶部 Card：头像 + 姓名 + 学号 + 学校；
 * - 下方 Card：dense ListTile 逐行展示资料。
 */

const { mount, ui, useState, useEffect, host } = require('zytb-plugin');

const {
  Scaffold,
  AppBar,
  ListView,
  Column,
  Row,
  Text,
  Card,
  ListTile,
  IconButton,
  TextField,
  Divider,
  SizedBox,
  Container,
  Center,
  Expanded,
  GestureDetector,
  ClipRRect,
  Image,
  Icon,
  FilledButton,
  CircularProgressIndicator,
} = ui;

function text(value) {
  return value == null ? '' : String(value);
}

function filled(value) {
  const s = text(value).trim();
  return s === '' ? '未填写' : s;
}

function genderLabel(value) {
  if (value === 1) return '男';
  if (value === 2) return '女';
  return '未填写';
}

function Profile(ctx) {
  const [profile, setProfile] = useState(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [editing, setEditing] = useState(false);
  const [surname, setSurname] = useState('');
  const [name, setName] = useState('');
  const [busy, setBusy] = useState(false);
  const [saved, setSaved] = useState(false);

  function apply(next) {
    setProfile(next);
    setSurname(text(next.surname));
    setName(text(next.name));
  }

  async function load() {
    setLoading(true);
    setError('');
    setSaved(false);
    try {
      apply(await host.profile.get());
    } catch (failure) {
      setError(failure.message);
    } finally {
      setLoading(false);
    }
  }

  useEffect(() => {
    load();
  }, []);

  function cancel() {
    if (busy) return;
    setEditing(false);
    setSaved(false);
    if (profile) {
      setSurname(text(profile.surname));
      setName(text(profile.name));
    }
  }

  function refresh() {
    if (busy) return;
    setEditing(false);
    load();
  }

  async function changeAvatar() {
    if (busy) return;
    setBusy(true);
    try {
      const picked = await host.profile.uploadAvatar();
      if (!picked || picked.cancelled) return;
      const updated = await host.profile.update({
        surname: profile.surname || '',
        name: profile.name || '',
        picture: picked.picture,
      });
      apply(updated.profile || { ...profile, picture: picked.picture, pictrue: picked.picture });
      host.toast('头像已更新');
    } catch (failure) {
      host.toast(`上传失败：${failure.message}`);
    } finally {
      setBusy(false);
    }
  }

  async function save() {
    if (busy) return;
    setBusy(true);
    try {
      const updated = await host.profile.update({
        surname: surname.trim(),
        name: name.trim(),
        picture: profile.pictrue || profile.picture || '',
      });
      apply(updated.profile || { ...profile, surname, name });
      setEditing(false);
      setSaved(true);
      host.toast('个人信息已保存');
    } catch (failure) {
      host.toast(`保存失败：${failure.message}`);
    } finally {
      setBusy(false);
    }
  }

  const actions = editing
    ? [
        IconButton({ icon: 'close', tooltip: '取消', disabled: busy, onPress: cancel }),
        IconButton({ icon: 'check', tooltip: '保存', disabled: busy, onPress: save }),
        IconButton({ icon: 'refresh', tooltip: '刷新', disabled: busy, onPress: refresh }),
      ]
    : [
        IconButton({
          icon: 'edit',
          tooltip: '编辑',
          onPress: () => {
            setSaved(false);
            setEditing(true);
          },
        }),
        IconButton({ icon: 'refresh', tooltip: '刷新', onPress: refresh }),
      ];

  const appBar = AppBar({ title: '个人信息' }, ...actions);

  if (loading) {
    return Scaffold(
      { appBar },
      Center(
        {},
        Column(
          { mainAxisSize: 'min', gap: 12 },
          CircularProgressIndicator({ size: 26 }),
          Text({ text: '正在加载个人信息…' })
        )
      )
    );
  }

  if (error || !profile) {
    return Scaffold(
      { appBar },
      Center(
        {},
        Column(
          { mainAxisSize: 'min', gap: 12, padding: 24 },
          Icon({ name: 'error', size: 42, color: 'error' }),
          Text({ text: error || '没有拿到个人信息', textAlign: 'center' }),
          FilledButton({ label: '重新加载', onPress: load })
        )
      )
    );
  }

  const fullName = [text(profile.surname), text(profile.name)].join('').trim();
  const displayName = fullName || text(profile.userName) || ctx.host.displayName || '未命名';
  const picture = text(profile.pictrue || profile.picture);
  const initial = displayName.slice(0, 1);

  const avatar = Container(
    {
      width: 84,
      height: 84,
      borderRadius: 42,
      color: 'surfaceContainerHighest',
      alignment: 'center',
    },
    picture
      ? ClipRRect(
          { borderRadius: 42 },
          Image({ url: picture, width: 84, height: 84, fit: 'cover' })
        )
      : Text({ text: initial, fontSize: 32, color: 'onSurfaceVariant' })
  );

  const header = Card(
    { padding: 20, margin: [8, 8, 8, 12] },
    Row(
      { gap: 16 },
      editing
        ? GestureDetector({ onTap: busy ? undefined : changeAvatar }, avatar)
        : avatar,
      Expanded(
        {},
        Column(
          { crossAxisAlignment: 'start', gap: 2 },
          editing
            ? Row(
                { gap: 8 },
                SizedBox(
                  { width: 72 },
                  TextField({
                    key: `surname:${text(profile.surname)}`,
                    label: '姓',
                    value: surname,
                    onChange: setSurname,
                  })
                ),
                Expanded(
                  {},
                  TextField({
                    key: `name:${text(profile.name)}`,
                    label: '名',
                    value: name,
                    onChange: setName,
                  })
                )
              )
            : Text({ text: displayName, fontSize: 24 }),
          Text({ text: filled(profile.number) }),
          ctx.host.schoolName
            ? Text({ text: ctx.host.schoolName, fontSize: 12 })
            : SizedBox({}),
          editing
            ? Text({ text: '点击头像更换，保存后生效', fontSize: 12, color: 'onSurfaceVariant' })
            : SizedBox({}),
          busy ? Text({ text: '正在保存…', fontSize: 12 }) : SizedBox({}),
          saved ? Text({ text: '个人信息已保存', fontSize: 12 }) : SizedBox({})
        )
      )
    )
  );

  const rows = [
    ['用户名', profile.userName],
    ['学号', profile.number],
    ['姓名', fullName],
    ['性别', genderLabel(profile.gender)],
    ['入学年份', profile.enterSchoolYear],
    ['年级', profile.gradeName],
    ['入学年级 ID', profile.enterSchoolYearGradeId],
    ['班级', profile.className],
    ['班级 ID', profile.classId],
    ['证件类型', profile.credentialsType],
    ['证件号码', profile.idNumber],
    ['出生日期', profile.brithDay],
    ['籍贯', profile.birthplace],
    ['民族', profile.nation],
    ['家庭住址', profile.homeAddress],
    ['手机号', profile.mobile],
    ['联系电话', profile.telephone],
    ['学籍状态', profile.schoolRollStatus ?? profile.schoolRollState],
    ['账号状态', profile.state],
  ];

  return Scaffold(
    { appBar },
    Center(
      {},
      Container(
        { maxWidth: 760 },
        ListView(
          { padding: [12, 12, 12, 32] },
          header,
          Card(
            { padding: 0, margin: [8, 0, 8, 0] },
            Column(
              {},
              rows.map((row, index) => [
                ListTile({
                  dense: true,
                  title: row[0],
                  trailingText: filled(row[1]),
                }),
                index === rows.length - 1
                  ? SizedBox({})
                  : Divider({ height: 1, thickness: 1 }),
              ])
            )
          )
        )
      )
    )
  );
}

mount(Profile);

module.exports = { Profile };


