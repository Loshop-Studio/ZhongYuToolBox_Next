// GENERATED FILE - do not edit by hand.
// tool/tb_schema/gen_factory.py
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

Widget? buildGeneratedTbWidget(
  String type,
  Map<String, Object?> props,
  List<Widget> children,
  ThemeData theme,
) {
  switch (type) {
    case 'AboutDialog':
      return AboutDialog(
        applicationName: (_str(props['applicationName']) ?? ''),
        applicationVersion: (_str(props['applicationVersion']) ?? ''),
        applicationIcon: _child(props['applicationIcon'], children),
        applicationLegalese: (_str(props['applicationLegalese']) ?? ''),
        children: _children(props['children'], children),
      );
    case 'AboutListTile':
      return AboutListTile(
        icon: _child(props['icon'], children),
        child: _child(props['child'], children),
        applicationName: (_str(props['applicationName']) ?? ''),
        applicationVersion: (_str(props['applicationVersion']) ?? ''),
        applicationIcon: _child(props['applicationIcon'], children),
        applicationLegalese: (_str(props['applicationLegalese']) ?? ''),
        aboutBoxChildren: _children(props['aboutBoxChildren'], children),
        dense: _bool(props['dense']),
      );
    case 'AbsorbPointer':
      return AbsorbPointer(
        ignoringSemantics: _bool(props['ignoringSemantics']),
      );
    case 'ActionChip':
      return ActionChip(
        avatar: _child(props['avatar'], children),
        label: _child(props['label'], children)!,
        labelStyle: _textStyle(props['labelStyle'], theme),
        labelPadding: _insets(props['labelPadding']),
        pressElevation: _double(props['pressElevation']),
        tooltip: (_str(props['tooltip']) ?? ''),
        backgroundColor: _color(props['backgroundColor'], theme),
        disabledColor: _color(props['disabledColor'], theme),
        padding: _insets(props['padding']),
        elevation: _double(props['elevation']),
        shadowColor: _color(props['shadowColor'], theme),
        surfaceTintColor: _color(props['surfaceTintColor'], theme),
        avatarBoxConstraints: _constraints(props['avatarBoxConstraints']),
      );
    case 'ActionListener':
      return ActionListener(
        listener: (throw UnimplementedError('tb: unsupported ActionListener.listener')),
        action: (throw UnimplementedError('tb: unsupported ActionListener.action')),
        child: _child(props['child'], children)!,
      );
    case 'Actions':
      return Actions(
        actions: (throw UnimplementedError('tb: unsupported Actions.actions')),
        child: _child(props['child'], children)!,
      );
    case 'AdaptiveTextSelectionToolbar':
      return AdaptiveTextSelectionToolbar(
        children: _children(props['children'], children),
        anchors: (throw UnimplementedError('tb: unsupported AdaptiveTextSelectionToolbar.anchors')),
      );
    case 'AlertDialog':
      return AlertDialog(
        icon: _child(props['icon'], children),
        iconPadding: _insets(props['iconPadding']),
        iconColor: _color(props['iconColor'], theme),
        title: _child(props['title'], children),
        titlePadding: _insets(props['titlePadding']),
        titleTextStyle: _textStyle(props['titleTextStyle'], theme),
        content: _child(props['content'], children),
        contentPadding: _insets(props['contentPadding']),
        contentTextStyle: _textStyle(props['contentTextStyle'], theme),
        actions: _children(props['actions'], children),
        actionsPadding: _insets(props['actionsPadding']),
        actionsAlignment: _enum(MainAxisAlignment.values, props['actionsAlignment']),
        actionsOverflowDirection: _enum(VerticalDirection.values, props['actionsOverflowDirection']),
        actionsOverflowButtonSpacing: _double(props['actionsOverflowButtonSpacing']),
        buttonPadding: _insets(props['buttonPadding']),
        backgroundColor: _color(props['backgroundColor'], theme),
        elevation: _double(props['elevation']),
        shadowColor: _color(props['shadowColor'], theme),
        surfaceTintColor: _color(props['surfaceTintColor'], theme),
        semanticLabel: (_str(props['semanticLabel']) ?? ''),
        insetPadding: _insets(props['insetPadding']),
        clipBehavior: _enum(Clip.values, props['clipBehavior']),
        alignment: _alignment(props['alignment']),
        constraints: _constraints(props['constraints']),
      );
    case 'Align':
      return Align(
        widthFactor: _double(props['widthFactor']),
        heightFactor: _double(props['heightFactor']),
      );
    case 'AlignTransition':
      return AlignTransition(
        alignment: (throw UnimplementedError('tb: unsupported AlignTransition.alignment')),
        child: _child(props['child'], children)!,
        widthFactor: _double(props['widthFactor']),
        heightFactor: _double(props['heightFactor']),
      );
    case 'AndroidView':
      return AndroidView(
        viewType: (_str(props['viewType']) ?? '')!,
        layoutDirection: _enum(TextDirection.values, props['layoutDirection']),
      );
    case 'AndroidViewSurface':
      return AndroidViewSurface(
        controller: (throw UnimplementedError('tb: unsupported AndroidViewSurface.controller')),
        hitTestBehavior: (throw UnimplementedError('tb: unsupported AndroidViewSurface.hitTestBehavior')),
        gestureRecognizers: (throw UnimplementedError('tb: unsupported AndroidViewSurface.gestureRecognizers')),
      );
    case 'AnimatedCrossFade':
      return AnimatedCrossFade(
        firstChild: _child(props['firstChild'], children)!,
        secondChild: _child(props['secondChild'], children)!,
        crossFadeState: (throw UnimplementedError('tb: unsupported AnimatedCrossFade.crossFadeState')),
        duration: _duration(props['duration'])!,
        reverseDuration: _duration(props['reverseDuration']),
      );
    case 'AnimatedIcon':
      return AnimatedIcon(
        icon: (throw UnimplementedError('tb: unsupported AnimatedIcon.icon')),
        progress: (throw UnimplementedError('tb: unsupported AnimatedIcon.progress')),
        color: _color(props['color'], theme),
        size: _double(props['size']),
        semanticLabel: (_str(props['semanticLabel']) ?? ''),
        textDirection: _enum(TextDirection.values, props['textDirection']),
      );
    case 'AnimatedModalBarrier':
      return AnimatedModalBarrier(
        color: (throw UnimplementedError('tb: unsupported AnimatedModalBarrier.color')),
        semanticsLabel: (_str(props['semanticsLabel']) ?? ''),
        barrierSemanticsDismissible: _bool(props['barrierSemanticsDismissible']),
        semanticsOnTapHint: (_str(props['semanticsOnTapHint']) ?? ''),
      );
    case 'AnimatedSize':
      return AnimatedSize(
        child: _child(props['child'], children),
        duration: _duration(props['duration'])!,
        reverseDuration: _duration(props['reverseDuration']),
      );
    case 'AnimatedSwitcher':
      return AnimatedSwitcher(
        child: _child(props['child'], children),
        duration: _duration(props['duration'])!,
        reverseDuration: _duration(props['reverseDuration']),
      );
    case 'AnimatedTheme':
      return AnimatedTheme(
        data: (throw UnimplementedError('tb: unsupported AnimatedTheme.data')),
        child: _child(props['child'], children)!,
      );
    case 'AppBar':
      return AppBar(
        leading: _child(props['leading'], children),
        title: _child(props['title'], children),
        actions: _children(props['actions'], children),
        flexibleSpace: _child(props['flexibleSpace'], children),
        elevation: _double(props['elevation']),
        scrolledUnderElevation: _double(props['scrolledUnderElevation']),
        shadowColor: _color(props['shadowColor'], theme),
        surfaceTintColor: _color(props['surfaceTintColor'], theme),
        backgroundColor: _color(props['backgroundColor'], theme),
        foregroundColor: _color(props['foregroundColor'], theme),
        centerTitle: _bool(props['centerTitle']),
        titleSpacing: _double(props['titleSpacing']),
        toolbarHeight: _double(props['toolbarHeight']),
        leadingWidth: _double(props['leadingWidth']),
        toolbarTextStyle: _textStyle(props['toolbarTextStyle'], theme),
        titleTextStyle: _textStyle(props['titleTextStyle'], theme),
        clipBehavior: _enum(Clip.values, props['clipBehavior']),
        actionsPadding: _insets(props['actionsPadding']),
      );
    case 'AspectRatio':
      return AspectRatio(
        aspectRatio: _double(props['aspectRatio'])!,
      );
    case 'Autocomplete':
      return Autocomplete(
        optionsBuilder: (throw UnimplementedError('tb: unsupported Autocomplete.optionsBuilder')),
      );
    case 'AutofillGroup':
      return AutofillGroup(
        child: _child(props['child'], children)!,
      );
    case 'AutomaticKeepAlive':
      return AutomaticKeepAlive(
        child: _child(props['child'], children)!,
      );
    case 'BackButtonListener':
      return BackButtonListener(
        child: _child(props['child'], children)!,
        onBackButtonPressed: (throw UnimplementedError('tb: unsupported BackButtonListener.onBackButtonPressed')),
      );
    case 'BackdropFilter':
      return BackdropFilter(
        filter: (throw UnimplementedError('tb: unsupported BackdropFilter.filter')),
      );
    case 'Badge':
      return Badge(
        backgroundColor: _color(props['backgroundColor'], theme),
        textColor: _color(props['textColor'], theme),
        smallSize: _double(props['smallSize']),
        largeSize: _double(props['largeSize']),
        textStyle: _textStyle(props['textStyle'], theme),
        padding: _insets(props['padding']),
        alignment: _alignment(props['alignment']),
        label: _child(props['label'], children),
        child: _child(props['child'], children),
      );
    case 'Banner':
      return Banner(
        child: _child(props['child'], children),
        message: (_str(props['message']) ?? '')!,
        textDirection: _enum(TextDirection.values, props['textDirection']),
        location: (throw UnimplementedError('tb: unsupported Banner.location')),
        layoutDirection: _enum(TextDirection.values, props['layoutDirection']),
      );
    case 'Baseline':
      return Baseline(
        baseline: _double(props['baseline'])!,
        baselineType: (throw UnimplementedError('tb: unsupported Baseline.baselineType')),
      );
    case 'BottomAppBar':
      return BottomAppBar(
        color: _color(props['color'], theme),
        elevation: _double(props['elevation']),
        child: _child(props['child'], children),
        padding: _insets(props['padding']),
        surfaceTintColor: _color(props['surfaceTintColor'], theme),
        shadowColor: _color(props['shadowColor'], theme),
        height: _double(props['height']),
      );
    case 'BottomNavigationBar':
      return BottomNavigationBar(
        items: (throw UnimplementedError('tb: unsupported BottomNavigationBar.items')),
        elevation: _double(props['elevation']),
        fixedColor: _color(props['fixedColor'], theme),
        backgroundColor: _color(props['backgroundColor'], theme),
        selectedItemColor: _color(props['selectedItemColor'], theme),
        unselectedItemColor: _color(props['unselectedItemColor'], theme),
        selectedLabelStyle: _textStyle(props['selectedLabelStyle'], theme),
        unselectedLabelStyle: _textStyle(props['unselectedLabelStyle'], theme),
        showSelectedLabels: _bool(props['showSelectedLabels']),
        showUnselectedLabels: _bool(props['showUnselectedLabels']),
        enableFeedback: _bool(props['enableFeedback']),
      );
    case 'BottomSheet':
      return BottomSheet(
        showDragHandle: _bool(props['showDragHandle']),
        dragHandleColor: _color(props['dragHandleColor'], theme),
        backgroundColor: _color(props['backgroundColor'], theme),
        shadowColor: _color(props['shadowColor'], theme),
        elevation: _double(props['elevation']),
        clipBehavior: _enum(Clip.values, props['clipBehavior']),
        constraints: _constraints(props['constraints']),
        onClosing: () {},
        builder: (throw UnimplementedError('tb: unsupported BottomSheet.builder')),
      );
    case 'Builder':
      return Builder(
        builder: (throw UnimplementedError('tb: unsupported Builder.builder')),
      );
    case 'ButtonBar':
      return ButtonBar(
        alignment: _enum(MainAxisAlignment.values, props['alignment']),
        mainAxisSize: _enum(MainAxisSize.values, props['mainAxisSize']),
        buttonMinWidth: _double(props['buttonMinWidth']),
        buttonHeight: _double(props['buttonHeight']),
        buttonPadding: _insets(props['buttonPadding']),
        buttonAlignedDropdown: _bool(props['buttonAlignedDropdown']),
        overflowDirection: _enum(VerticalDirection.values, props['overflowDirection']),
        overflowButtonSpacing: _double(props['overflowButtonSpacing']),
      );
    case 'CalendarDatePicker':
      return CalendarDatePicker(
        initialDate: (throw UnimplementedError('tb: unsupported CalendarDatePicker.initialDate')),
        firstDate: (throw UnimplementedError('tb: unsupported CalendarDatePicker.firstDate')),
        lastDate: (throw UnimplementedError('tb: unsupported CalendarDatePicker.lastDate')),
        onDateChanged: (_) {},
      );
    case 'CallbackShortcuts':
      return CallbackShortcuts(
        bindings: (throw UnimplementedError('tb: unsupported CallbackShortcuts.bindings')),
        child: _child(props['child'], children)!,
      );
    case 'Card':
      return Card(
        color: _color(props['color'], theme),
        shadowColor: _color(props['shadowColor'], theme),
        surfaceTintColor: _color(props['surfaceTintColor'], theme),
        elevation: _double(props['elevation']),
        margin: _insets(props['margin']),
        clipBehavior: _enum(Clip.values, props['clipBehavior']),
        child: _child(props['child'], children),
      );
    case 'CardTheme':
      return CardTheme(
        clipBehavior: _enum(Clip.values, props['clipBehavior']),
        color: _color(props['color'], theme),
        surfaceTintColor: _color(props['surfaceTintColor'], theme),
        shadowColor: _color(props['shadowColor'], theme),
        elevation: _double(props['elevation']),
        margin: _insets(props['margin']),
        child: _child(props['child'], children),
      );
    case 'Checkbox':
      return Checkbox(
        value: _bool(props['value']),
        onChanged: (_) {},
        activeColor: _color(props['activeColor'], theme),
        checkColor: _color(props['checkColor'], theme),
        focusColor: _color(props['focusColor'], theme),
        hoverColor: _color(props['hoverColor'], theme),
        splashRadius: _double(props['splashRadius']),
        semanticLabel: (_str(props['semanticLabel']) ?? ''),
      );
    case 'CheckboxListTile':
      return CheckboxListTile(
        value: _bool(props['value']),
        onChanged: (_) {},
        activeColor: _color(props['activeColor'], theme),
        checkColor: _color(props['checkColor'], theme),
        hoverColor: _color(props['hoverColor'], theme),
        splashRadius: _double(props['splashRadius']),
        enabled: _bool(props['enabled']),
        tileColor: _color(props['tileColor'], theme),
        title: _child(props['title'], children),
        subtitle: _child(props['subtitle'], children),
        isThreeLine: _bool(props['isThreeLine']),
        dense: _bool(props['dense']),
        secondary: _child(props['secondary'], children),
        contentPadding: _insets(props['contentPadding']),
        selectedTileColor: _color(props['selectedTileColor'], theme),
        enableFeedback: _bool(props['enableFeedback']),
        checkboxSemanticLabel: (_str(props['checkboxSemanticLabel']) ?? ''),
      );
    case 'CheckboxMenuButton':
      return CheckboxMenuButton(
        value: _bool(props['value']),
        onChanged: (_) {},
        trailingIcon: _child(props['trailingIcon'], children),
        child: _child(props['child'], children),
      );
    case 'CheckedModeBanner':
      return CheckedModeBanner(
        child: _child(props['child'], children)!,
      );
    case 'Chip':
      return Chip(
        avatar: _child(props['avatar'], children),
        label: _child(props['label'], children)!,
        labelStyle: _textStyle(props['labelStyle'], theme),
        labelPadding: _insets(props['labelPadding']),
        deleteIcon: _child(props['deleteIcon'], children),
        deleteIconColor: _color(props['deleteIconColor'], theme),
        deleteButtonTooltipMessage: (_str(props['deleteButtonTooltipMessage']) ?? ''),
        backgroundColor: _color(props['backgroundColor'], theme),
        padding: _insets(props['padding']),
        elevation: _double(props['elevation']),
        shadowColor: _color(props['shadowColor'], theme),
        surfaceTintColor: _color(props['surfaceTintColor'], theme),
        avatarBoxConstraints: _constraints(props['avatarBoxConstraints']),
        deleteIconBoxConstraints: _constraints(props['deleteIconBoxConstraints']),
      );
    case 'ChoiceChip':
      return ChoiceChip(
        avatar: _child(props['avatar'], children),
        label: _child(props['label'], children)!,
        labelStyle: _textStyle(props['labelStyle'], theme),
        labelPadding: _insets(props['labelPadding']),
        pressElevation: _double(props['pressElevation']),
        selected: _bool(props['selected'])!,
        selectedColor: _color(props['selectedColor'], theme),
        disabledColor: _color(props['disabledColor'], theme),
        tooltip: (_str(props['tooltip']) ?? ''),
        backgroundColor: _color(props['backgroundColor'], theme),
        padding: _insets(props['padding']),
        elevation: _double(props['elevation']),
        shadowColor: _color(props['shadowColor'], theme),
        surfaceTintColor: _color(props['surfaceTintColor'], theme),
        selectedShadowColor: _color(props['selectedShadowColor'], theme),
        showCheckmark: _bool(props['showCheckmark']),
        checkmarkColor: _color(props['checkmarkColor'], theme),
        avatarBoxConstraints: _constraints(props['avatarBoxConstraints']),
      );
    case 'CircleAvatar':
      return CircleAvatar(
        child: _child(props['child'], children),
        backgroundColor: _color(props['backgroundColor'], theme),
        foregroundColor: _color(props['foregroundColor'], theme),
        radius: _double(props['radius']),
        minRadius: _double(props['minRadius']),
        maxRadius: _double(props['maxRadius']),
      );
    case 'ColorFiltered':
      return ColorFiltered(
        colorFilter: (throw UnimplementedError('tb: unsupported ColorFiltered.colorFilter')),
      );
    case 'ColoredBox':
      return ColoredBox(
        color: _color(props['color'], theme)!,
      );
    case 'CompositedTransformFollower':
      return CompositedTransformFollower(
        link: (throw UnimplementedError('tb: unsupported CompositedTransformFollower.link')),
      );
    case 'CompositedTransformTarget':
      return CompositedTransformTarget(
        link: (throw UnimplementedError('tb: unsupported CompositedTransformTarget.link')),
      );
    case 'ConstrainedBox':
      return ConstrainedBox(
        constraints: _constraints(props['constraints'])!,
      );
    case 'ConstraintsTransformBox':
      return ConstraintsTransformBox(
        textDirection: _enum(TextDirection.values, props['textDirection']),
        constraintsTransform: (throw UnimplementedError('tb: unsupported ConstraintsTransformBox.constraintsTransform')),
      );
    case 'Container':
      return Container(
        alignment: _alignment(props['alignment']),
        padding: _insets(props['padding']),
        color: _color(props['color'], theme),
        width: _double(props['width']),
        height: _double(props['height']),
        constraints: _constraints(props['constraints']),
        margin: _insets(props['margin']),
        transformAlignment: _alignment(props['transformAlignment']),
        child: _child(props['child'], children),
      );
    case 'CupertinoActionSheet':
      return CupertinoActionSheet(
        title: _child(props['title'], children),
        message: _child(props['message'], children),
        actions: _children(props['actions'], children),
        cancelButton: _child(props['cancelButton'], children),
      );
    case 'CupertinoActionSheetAction':
      return CupertinoActionSheetAction(
        onPressed: () {},
        child: _child(props['child'], children)!,
      );
    case 'CupertinoActivityIndicator':
      return CupertinoActivityIndicator(
        color: _color(props['color'], theme),
      );
    case 'CupertinoAdaptiveTextSelectionToolbar':
      return CupertinoAdaptiveTextSelectionToolbar(
        children: _children(props['children'], children),
        anchors: (throw UnimplementedError('tb: unsupported CupertinoAdaptiveTextSelectionToolbar.anchors')),
      );
    case 'CupertinoAlertDialog':
      return CupertinoAlertDialog(
        title: _child(props['title'], children),
        content: _child(props['content'], children),
      );
    case 'CupertinoApp':
      return CupertinoApp(
        home: _child(props['home'], children),
        initialRoute: (_str(props['initialRoute']) ?? ''),
        title: (_str(props['title']) ?? ''),
        color: _color(props['color'], theme),
        restorationScopeId: (_str(props['restorationScopeId']) ?? ''),
      );
    case 'CupertinoButton':
      return CupertinoButton(
        child: _child(props['child'], children)!,
        padding: _insets(props['padding']),
        color: _color(props['color'], theme),
        foregroundColor: _color(props['foregroundColor'], theme),
        minSize: _double(props['minSize']),
        pressedOpacity: _double(props['pressedOpacity']),
        borderRadius: _radius(props['borderRadius']),
        focusColor: _color(props['focusColor'], theme),
        onPressed: () {},
      );
    case 'CupertinoCheckbox':
      return CupertinoCheckbox(
        value: _bool(props['value']),
        onChanged: (_) {},
        activeColor: _color(props['activeColor'], theme),
        inactiveColor: _color(props['inactiveColor'], theme),
        checkColor: _color(props['checkColor'], theme),
        focusColor: _color(props['focusColor'], theme),
        semanticLabel: (_str(props['semanticLabel']) ?? ''),
      );
    case 'CupertinoContextMenuAction':
      return CupertinoContextMenuAction(
        child: _child(props['child'], children)!,
        trailingIcon: _iconData(props['trailingIcon']),
      );
    case 'CupertinoDatePicker':
      return CupertinoDatePicker(
        onDateTimeChanged: (_) {},
        maximumYear: _int(props['maximumYear']),
        backgroundColor: _color(props['backgroundColor'], theme),
      );
    case 'CupertinoDesktopTextSelectionToolbar':
      return CupertinoDesktopTextSelectionToolbar(
        anchor: (throw UnimplementedError('tb: unsupported CupertinoDesktopTextSelectionToolbar.anchor')),
        children: _children(props['children'], children)!,
      );
    case 'CupertinoDialogAction':
      return CupertinoDialogAction(
        textStyle: _textStyle(props['textStyle'], theme),
        child: _child(props['child'], children)!,
      );
    case 'CupertinoExpansionTile':
      return CupertinoExpansionTile(
        title: _child(props['title'], children)!,
        child: _child(props['child'], children)!,
      );
    case 'CupertinoFormRow':
      return CupertinoFormRow(
        child: _child(props['child'], children)!,
        prefix: _child(props['prefix'], children),
        padding: _insets(props['padding']),
        helper: _child(props['helper'], children),
        error: _child(props['error'], children),
      );
    case 'CupertinoFormSection':
      return CupertinoFormSection(
        children: _children(props['children'], children)!,
        header: _child(props['header'], children),
        footer: _child(props['footer'], children),
      );
    case 'CupertinoFullscreenDialogTransition':
      return CupertinoFullscreenDialogTransition(
        primaryRouteAnimation: (throw UnimplementedError('tb: unsupported CupertinoFullscreenDialogTransition.primaryRouteAnimation')),
        secondaryRouteAnimation: (throw UnimplementedError('tb: unsupported CupertinoFullscreenDialogTransition.secondaryRouteAnimation')),
        child: _child(props['child'], children)!,
        linearTransition: _bool(props['linearTransition'])!,
      );
    case 'CupertinoLinearActivityIndicator':
      return CupertinoLinearActivityIndicator(
        progress: _double(props['progress'])!,
        color: _color(props['color'], theme),
      );
    case 'CupertinoListSection':
      return CupertinoListSection(
        children: _children(props['children'], children),
        header: _child(props['header'], children),
        footer: _child(props['footer'], children),
        additionalDividerMargin: _double(props['additionalDividerMargin']),
        topMargin: _double(props['topMargin']),
        hasLeading: props['hasLeading'] == null ? true : _bool(props['hasLeading'])!,
        separatorColor: _color(props['separatorColor'], theme),
      );
    case 'CupertinoListTile':
      return CupertinoListTile(
        title: _child(props['title'], children)!,
        subtitle: _child(props['subtitle'], children),
        additionalInfo: _child(props['additionalInfo'], children),
        leading: _child(props['leading'], children),
        trailing: _child(props['trailing'], children),
        backgroundColor: _color(props['backgroundColor'], theme),
        backgroundColorActivated: _color(props['backgroundColorActivated'], theme),
        padding: _insets(props['padding']),
      );
    case 'CupertinoNavigationBar':
      return CupertinoNavigationBar(
        leading: _child(props['leading'], children),
        previousPageTitle: (_str(props['previousPageTitle']) ?? ''),
        middle: _child(props['middle'], children),
        trailing: _child(props['trailing'], children),
        backgroundColor: _color(props['backgroundColor'], theme),
      );
    case 'CupertinoNavigationBarBackButton':
      return CupertinoNavigationBarBackButton(
        color: _color(props['color'], theme),
        previousPageTitle: (_str(props['previousPageTitle']) ?? ''),
      );
    case 'CupertinoPageScaffold':
      return CupertinoPageScaffold(
        backgroundColor: _color(props['backgroundColor'], theme),
        child: _child(props['child'], children)!,
      );
    case 'CupertinoPageTransition':
      return CupertinoPageTransition(
        primaryRouteAnimation: (throw UnimplementedError('tb: unsupported CupertinoPageTransition.primaryRouteAnimation')),
        secondaryRouteAnimation: (throw UnimplementedError('tb: unsupported CupertinoPageTransition.secondaryRouteAnimation')),
        child: _child(props['child'], children)!,
        linearTransition: _bool(props['linearTransition'])!,
      );
    case 'CupertinoPicker':
      return CupertinoPicker(
        backgroundColor: _color(props['backgroundColor'], theme),
        itemExtent: _double(props['itemExtent'])!,
        onSelectedItemChanged: (_) {},
        children: _children(props['children'], children)!,
        selectionOverlay: _child(props['selectionOverlay'], children),
        looping: props['looping'] == null ? false : _bool(props['looping'])!,
      );
    case 'CupertinoPopupSurface':
      return CupertinoPopupSurface(
        child: _child(props['child'], children)!,
      );
    case 'CupertinoRadio':
      return CupertinoRadio(
        value: (throw UnimplementedError('tb: unsupported CupertinoRadio.value')),
        activeColor: _color(props['activeColor'], theme),
        inactiveColor: _color(props['inactiveColor'], theme),
        fillColor: _color(props['fillColor'], theme),
        focusColor: _color(props['focusColor'], theme),
        enabled: _bool(props['enabled']),
      );
    case 'CupertinoSearchTextField':
      return CupertinoSearchTextField(
        style: _textStyle(props['style'], theme),
        placeholder: (_str(props['placeholder']) ?? ''),
        placeholderStyle: _textStyle(props['placeholderStyle'], theme),
        backgroundColor: _color(props['backgroundColor'], theme),
        borderRadius: _radius(props['borderRadius']),
        restorationId: (_str(props['restorationId']) ?? ''),
        enabled: _bool(props['enabled']),
        cursorHeight: _double(props['cursorHeight']),
        cursorColor: _color(props['cursorColor'], theme),
      );
    case 'CupertinoSegmentedControl':
      return CupertinoSegmentedControl(
        children: (throw UnimplementedError('tb: unsupported CupertinoSegmentedControl.children')),
        onValueChanged: (_) {},
        unselectedColor: _color(props['unselectedColor'], theme),
        selectedColor: _color(props['selectedColor'], theme),
        borderColor: _color(props['borderColor'], theme),
        pressedColor: _color(props['pressedColor'], theme),
        disabledColor: _color(props['disabledColor'], theme),
        disabledTextColor: _color(props['disabledTextColor'], theme),
        padding: _insets(props['padding']),
      );
    case 'CupertinoSheetTransition':
      return CupertinoSheetTransition(
        primaryRouteAnimation: (throw UnimplementedError('tb: unsupported CupertinoSheetTransition.primaryRouteAnimation')),
        secondaryRouteAnimation: (throw UnimplementedError('tb: unsupported CupertinoSheetTransition.secondaryRouteAnimation')),
        child: _child(props['child'], children)!,
        linearTransition: _bool(props['linearTransition'])!,
      );
    case 'CupertinoSlider':
      return CupertinoSlider(
        value: _double(props['value'])!,
        onChanged: (_) {},
        divisions: _int(props['divisions']),
        activeColor: _color(props['activeColor'], theme),
      );
    case 'CupertinoSlidingSegmentedControl':
      return CupertinoSlidingSegmentedControl(
        children: (throw UnimplementedError('tb: unsupported CupertinoSlidingSegmentedControl.children')),
        onValueChanged: (_) {},
      );
    case 'CupertinoSliverNavigationBar':
      return CupertinoSliverNavigationBar(
        largeTitle: _child(props['largeTitle'], children),
        leading: _child(props['leading'], children),
        previousPageTitle: (_str(props['previousPageTitle']) ?? ''),
        middle: _child(props['middle'], children),
        trailing: _child(props['trailing'], children),
        backgroundColor: _color(props['backgroundColor'], theme),
      );
    case 'CupertinoSpellCheckSuggestionsToolbar':
      return CupertinoSpellCheckSuggestionsToolbar(
        anchors: (throw UnimplementedError('tb: unsupported CupertinoSpellCheckSuggestionsToolbar.anchors')),
        buttonItems: (throw UnimplementedError('tb: unsupported CupertinoSpellCheckSuggestionsToolbar.buttonItems')),
      );
    case 'CupertinoSwitch':
      return CupertinoSwitch(
        value: _bool(props['value'])!,
        onChanged: (_) {},
        activeColor: _color(props['activeColor'], theme),
        trackColor: _color(props['trackColor'], theme),
        activeTrackColor: _color(props['activeTrackColor'], theme),
        inactiveTrackColor: _color(props['inactiveTrackColor'], theme),
        thumbColor: _color(props['thumbColor'], theme),
        inactiveThumbColor: _color(props['inactiveThumbColor'], theme),
        applyTheme: _bool(props['applyTheme']),
        focusColor: _color(props['focusColor'], theme),
        onLabelColor: _color(props['onLabelColor'], theme),
        offLabelColor: _color(props['offLabelColor'], theme),
      );
    case 'CupertinoTabBar':
      return CupertinoTabBar(
        items: (throw UnimplementedError('tb: unsupported CupertinoTabBar.items')),
        backgroundColor: _color(props['backgroundColor'], theme),
        activeColor: _color(props['activeColor'], theme),
      );
    case 'CupertinoTabScaffold':
      return CupertinoTabScaffold(
        tabBar: (throw UnimplementedError('tb: unsupported CupertinoTabScaffold.tabBar')),
        tabBuilder: (throw UnimplementedError('tb: unsupported CupertinoTabScaffold.tabBuilder')),
        backgroundColor: _color(props['backgroundColor'], theme),
        restorationId: (_str(props['restorationId']) ?? ''),
      );
    case 'CupertinoTabView':
      return CupertinoTabView(
        defaultTitle: (_str(props['defaultTitle']) ?? ''),
        restorationScopeId: (_str(props['restorationScopeId']) ?? ''),
      );
    case 'CupertinoTextField':
      return CupertinoTextField(
        placeholder: (_str(props['placeholder']) ?? ''),
        placeholderStyle: _textStyle(props['placeholderStyle'], theme),
        prefix: _child(props['prefix'], children),
        suffix: _child(props['suffix'], children),
        clearButtonSemanticLabel: (_str(props['clearButtonSemanticLabel']) ?? ''),
        style: _textStyle(props['style'], theme),
        textDirection: _enum(TextDirection.values, props['textDirection']),
        showCursor: _bool(props['showCursor']),
        autocorrect: _bool(props['autocorrect']),
        maxLines: _int(props['maxLines']),
        minLines: _int(props['minLines']),
        maxLength: _int(props['maxLength']),
        cursorHeight: _double(props['cursorHeight']),
        cursorColor: _color(props['cursorColor'], theme),
        enableInteractiveSelection: _bool(props['enableInteractiveSelection']),
        selectAllOnFocus: _bool(props['selectAllOnFocus']),
        restorationId: (_str(props['restorationId']) ?? ''),
      );
    case 'CupertinoTextMagnifier':
      return CupertinoTextMagnifier(
        controller: (throw UnimplementedError('tb: unsupported CupertinoTextMagnifier.controller')),
        magnifierInfo: (throw UnimplementedError('tb: unsupported CupertinoTextMagnifier.magnifierInfo')),
      );
    case 'CupertinoTextSelectionToolbar':
      return CupertinoTextSelectionToolbar(
        anchorAbove: (throw UnimplementedError('tb: unsupported CupertinoTextSelectionToolbar.anchorAbove')),
        anchorBelow: (throw UnimplementedError('tb: unsupported CupertinoTextSelectionToolbar.anchorBelow')),
        children: _children(props['children'], children)!,
      );
    case 'CupertinoTheme':
      return CupertinoTheme(
        data: (throw UnimplementedError('tb: unsupported CupertinoTheme.data')),
        child: _child(props['child'], children)!,
      );
    case 'CupertinoTimerPicker':
      return CupertinoTimerPicker(
        backgroundColor: _color(props['backgroundColor'], theme),
        onTimerDurationChanged: (_) {},
      );
    case 'CustomMultiChildLayout':
      return CustomMultiChildLayout(
        delegate: (throw UnimplementedError('tb: unsupported CustomMultiChildLayout.delegate')),
      );
    case 'CustomSingleChildLayout':
      return CustomSingleChildLayout(
        delegate: (throw UnimplementedError('tb: unsupported CustomSingleChildLayout.delegate')),
      );
    case 'DataTable':
      return DataTable(
        columns: (throw UnimplementedError('tb: unsupported DataTable.columns')),
        sortColumnIndex: _int(props['sortColumnIndex']),
        dataRowHeight: _double(props['dataRowHeight']),
        dataRowMinHeight: _double(props['dataRowMinHeight']),
        dataRowMaxHeight: _double(props['dataRowMaxHeight']),
        dataTextStyle: _textStyle(props['dataTextStyle'], theme),
        headingRowHeight: _double(props['headingRowHeight']),
        headingTextStyle: _textStyle(props['headingTextStyle'], theme),
        horizontalMargin: _double(props['horizontalMargin']),
        columnSpacing: _double(props['columnSpacing']),
        dividerThickness: _double(props['dividerThickness']),
        rows: (throw UnimplementedError('tb: unsupported DataTable.rows')),
        checkboxHorizontalMargin: _double(props['checkboxHorizontalMargin']),
      );
    case 'DatePickerDialog':
      return DatePickerDialog(
        firstDate: (throw UnimplementedError('tb: unsupported DatePickerDialog.firstDate')),
        lastDate: (throw UnimplementedError('tb: unsupported DatePickerDialog.lastDate')),
        cancelText: (_str(props['cancelText']) ?? ''),
        confirmText: (_str(props['confirmText']) ?? ''),
        helpText: (_str(props['helpText']) ?? ''),
        errorFormatText: (_str(props['errorFormatText']) ?? ''),
        errorInvalidText: (_str(props['errorInvalidText']) ?? ''),
        fieldHintText: (_str(props['fieldHintText']) ?? ''),
        fieldLabelText: (_str(props['fieldLabelText']) ?? ''),
        restorationId: (_str(props['restorationId']) ?? ''),
      );
    case 'DateRangePickerDialog':
      return DateRangePickerDialog(
        firstDate: (throw UnimplementedError('tb: unsupported DateRangePickerDialog.firstDate')),
        lastDate: (throw UnimplementedError('tb: unsupported DateRangePickerDialog.lastDate')),
        helpText: (_str(props['helpText']) ?? ''),
        cancelText: (_str(props['cancelText']) ?? ''),
        confirmText: (_str(props['confirmText']) ?? ''),
        saveText: (_str(props['saveText']) ?? ''),
        errorInvalidRangeText: (_str(props['errorInvalidRangeText']) ?? ''),
        errorFormatText: (_str(props['errorFormatText']) ?? ''),
        errorInvalidText: (_str(props['errorInvalidText']) ?? ''),
        fieldStartHintText: (_str(props['fieldStartHintText']) ?? ''),
        fieldEndHintText: (_str(props['fieldEndHintText']) ?? ''),
        fieldStartLabelText: (_str(props['fieldStartLabelText']) ?? ''),
        fieldEndLabelText: (_str(props['fieldEndLabelText']) ?? ''),
        restorationId: (_str(props['restorationId']) ?? ''),
      );
    case 'DecoratedBox':
      return DecoratedBox(
        decoration: (throw UnimplementedError('tb: unsupported DecoratedBox.decoration')),
      );
    case 'DecoratedBoxTransition':
      return DecoratedBoxTransition(
        decoration: (throw UnimplementedError('tb: unsupported DecoratedBoxTransition.decoration')),
        child: _child(props['child'], children)!,
      );
    case 'DecoratedSliver':
      return DecoratedSliver(
        decoration: (throw UnimplementedError('tb: unsupported DecoratedSliver.decoration')),
        sliver: _child(props['sliver'], children),
      );
    case 'DefaultTabController':
      return DefaultTabController(
        length: _int(props['length'])!,
        child: _child(props['child'], children)!,
        animationDuration: _duration(props['animationDuration']),
      );
    case 'DefaultTextEditingShortcuts':
      return DefaultTextEditingShortcuts(
        child: _child(props['child'], children)!,
      );
    case 'DefaultTextStyleTransition':
      return DefaultTextStyleTransition(
        style: (throw UnimplementedError('tb: unsupported DefaultTextStyleTransition.style')),
        child: _child(props['child'], children)!,
        textAlign: _enum(TextAlign.values, props['textAlign']),
        maxLines: _int(props['maxLines']),
      );
    case 'DesktopTextSelectionToolbar':
      return DesktopTextSelectionToolbar(
        anchor: (throw UnimplementedError('tb: unsupported DesktopTextSelectionToolbar.anchor')),
        children: _children(props['children'], children)!,
      );
    case 'DesktopTextSelectionToolbarButton':
      return DesktopTextSelectionToolbarButton(
        onPressed: () {},
        child: _child(props['child'], children)!,
      );
    case 'Dialog':
      return Dialog(
        backgroundColor: _color(props['backgroundColor'], theme),
        elevation: _double(props['elevation']),
        shadowColor: _color(props['shadowColor'], theme),
        surfaceTintColor: _color(props['surfaceTintColor'], theme),
        insetPadding: _insets(props['insetPadding']),
        clipBehavior: _enum(Clip.values, props['clipBehavior']),
        alignment: _alignment(props['alignment']),
        child: _child(props['child'], children),
        constraints: _constraints(props['constraints']),
      );
    case 'DisplayFeatureSubScreen':
      return DisplayFeatureSubScreen(
        child: _child(props['child'], children)!,
      );
    case 'Divider':
      return Divider(
        height: _double(props['height']),
        thickness: _double(props['thickness']),
        indent: _double(props['indent']),
        endIndent: _double(props['endIndent']),
        color: _color(props['color'], theme),
      );
    case 'DragTarget':
      return DragTarget(
        builder: (throw UnimplementedError('tb: unsupported DragTarget.builder')),
      );
    case 'Draggable':
      return Draggable(
        child: _child(props['child'], children)!,
        feedback: _child(props['feedback'], children)!,
        axis: _enum(Axis.values, props['axis']),
        childWhenDragging: _child(props['childWhenDragging'], children),
        affinity: _enum(Axis.values, props['affinity']),
        maxSimultaneousDrags: _int(props['maxSimultaneousDrags']),
      );
    case 'DraggableScrollableActuator':
      return DraggableScrollableActuator(
        child: _child(props['child'], children)!,
      );
    case 'DraggableScrollableSheet':
      return DraggableScrollableSheet(
        snapAnimationDuration: _duration(props['snapAnimationDuration']),
        builder: (throw UnimplementedError('tb: unsupported DraggableScrollableSheet.builder')),
      );
    case 'Drawer':
      return Drawer(
        backgroundColor: _color(props['backgroundColor'], theme),
        elevation: _double(props['elevation']),
        shadowColor: _color(props['shadowColor'], theme),
        surfaceTintColor: _color(props['surfaceTintColor'], theme),
        width: _double(props['width']),
        child: _child(props['child'], children),
        semanticLabel: (_str(props['semanticLabel']) ?? ''),
        clipBehavior: _enum(Clip.values, props['clipBehavior']),
      );
    case 'DrawerHeader':
      return DrawerHeader(
        margin: _insets(props['margin']),
        child: _child(props['child'], children),
      );
    case 'DropdownButton':
      return DropdownButton(
        items: (throw UnimplementedError('tb: unsupported DropdownButton.items')),
        hint: _child(props['hint'], children),
        disabledHint: _child(props['disabledHint'], children),
        onChanged: (_) {},
        style: _textStyle(props['style'], theme),
        underline: _child(props['underline'], children),
        icon: _child(props['icon'], children),
        iconDisabledColor: _color(props['iconDisabledColor'], theme),
        iconEnabledColor: _color(props['iconEnabledColor'], theme),
        itemHeight: _double(props['itemHeight']),
        menuWidth: _double(props['menuWidth']),
        focusColor: _color(props['focusColor'], theme),
        dropdownColor: _color(props['dropdownColor'], theme),
        menuMaxHeight: _double(props['menuMaxHeight']),
        enableFeedback: _bool(props['enableFeedback']),
        borderRadius: _radius(props['borderRadius']),
        padding: _insets(props['padding']),
      );
    case 'DropdownMenu':
      return DropdownMenu(
        width: _double(props['width']),
        menuHeight: _double(props['menuHeight']),
        leadingIcon: _child(props['leadingIcon'], children),
        trailingIcon: _child(props['trailingIcon'], children),
        label: _child(props['label'], children),
        hintText: (_str(props['hintText']) ?? ''),
        helperText: (_str(props['helperText']) ?? ''),
        errorText: (_str(props['errorText']) ?? ''),
        selectedTrailingIcon: _child(props['selectedTrailingIcon'], children),
        textStyle: _textStyle(props['textStyle'], theme),
        requestFocusOnTap: _bool(props['requestFocusOnTap']),
        expandedInsets: _insets(props['expandedInsets']),
        dropdownMenuEntries: (throw UnimplementedError('tb: unsupported DropdownMenu.dropdownMenuEntries')),
        maxLines: _int(props['maxLines']),
        cursorHeight: _double(props['cursorHeight']),
        restorationId: (_str(props['restorationId']) ?? ''),
      );
    case 'DualTransitionBuilder':
      return DualTransitionBuilder(
        animation: (throw UnimplementedError('tb: unsupported DualTransitionBuilder.animation')),
        forwardBuilder: (throw UnimplementedError('tb: unsupported DualTransitionBuilder.forwardBuilder')),
        reverseBuilder: (throw UnimplementedError('tb: unsupported DualTransitionBuilder.reverseBuilder')),
        child: _child(props['child'], children),
      );
    case 'EditableText':
      return EditableText(
        controller: (throw UnimplementedError('tb: unsupported EditableText.controller')),
        focusNode: (throw UnimplementedError('tb: unsupported EditableText.focusNode')),
        autocorrect: _bool(props['autocorrect']),
        style: _textStyle(props['style'], theme)!,
        cursorColor: _color(props['cursorColor'], theme)!,
        backgroundCursorColor: _color(props['backgroundCursorColor'], theme)!,
        textDirection: _enum(TextDirection.values, props['textDirection']),
        textScaleFactor: _double(props['textScaleFactor']),
        maxLines: _int(props['maxLines']),
        minLines: _int(props['minLines']),
        showCursor: _bool(props['showCursor']),
        selectionColor: _color(props['selectionColor'], theme),
        cursorHeight: _double(props['cursorHeight']),
        enableInteractiveSelection: _bool(props['enableInteractiveSelection']),
        selectAllOnFocus: _bool(props['selectAllOnFocus']),
        autocorrectionTextRectColor: _color(props['autocorrectionTextRectColor'], theme),
        restorationId: (_str(props['restorationId']) ?? ''),
      );
    case 'ExcludeFocus':
      return ExcludeFocus(
        child: _child(props['child'], children)!,
      );
    case 'ExcludeFocusTraversal':
      return ExcludeFocusTraversal(
        child: _child(props['child'], children)!,
      );
    case 'ExpandIcon':
      return ExpandIcon(
        onPressed: (_) {},
        color: _color(props['color'], theme),
        disabledColor: _color(props['disabledColor'], theme),
        expandedColor: _color(props['expandedColor'], theme),
        splashColor: _color(props['splashColor'], theme),
        highlightColor: _color(props['highlightColor'], theme),
      );
    case 'Expansible':
      return Expansible(
        headerBuilder: (throw UnimplementedError('tb: unsupported Expansible.headerBuilder')),
        bodyBuilder: (throw UnimplementedError('tb: unsupported Expansible.bodyBuilder')),
        controller: (throw UnimplementedError('tb: unsupported Expansible.controller')),
        reverseCurve: _curve(props['reverseCurve']),
      );
    case 'ExpansionPanelList':
      return ExpansionPanelList(
        dividerColor: _color(props['dividerColor'], theme),
        expandIconColor: _color(props['expandIconColor'], theme),
      );
    case 'ExpansionTile':
      return ExpansionTile(
        leading: _child(props['leading'], children),
        title: _child(props['title'], children)!,
        subtitle: _child(props['subtitle'], children),
        trailing: _child(props['trailing'], children),
        tilePadding: _insets(props['tilePadding']),
        expandedCrossAxisAlignment: _enum(CrossAxisAlignment.values, props['expandedCrossAxisAlignment']),
        expandedAlignment: _alignment(props['expandedAlignment']),
        childrenPadding: _insets(props['childrenPadding']),
        backgroundColor: _color(props['backgroundColor'], theme),
        collapsedBackgroundColor: _color(props['collapsedBackgroundColor'], theme),
        textColor: _color(props['textColor'], theme),
        collapsedTextColor: _color(props['collapsedTextColor'], theme),
        iconColor: _color(props['iconColor'], theme),
        collapsedIconColor: _color(props['collapsedIconColor'], theme),
        clipBehavior: _enum(Clip.values, props['clipBehavior']),
        dense: _bool(props['dense']),
        splashColor: _color(props['splashColor'], theme),
        minTileHeight: _double(props['minTileHeight']),
        enableFeedback: _bool(props['enableFeedback']),
      );
    case 'FadeInImage':
      return FadeInImage(
        placeholder: (throw UnimplementedError('tb: unsupported FadeInImage.placeholder')),
        image: (throw UnimplementedError('tb: unsupported FadeInImage.image')),
        imageSemanticLabel: (_str(props['imageSemanticLabel']) ?? ''),
        color: _color(props['color'], theme),
        placeholderColor: _color(props['placeholderColor'], theme),
        width: _double(props['width']),
        height: _double(props['height']),
        fit: _enum(BoxFit.values, props['fit']),
        placeholderFit: _enum(BoxFit.values, props['placeholderFit']),
      );
    case 'FadeTransition':
      return FadeTransition(
        opacity: (throw UnimplementedError('tb: unsupported FadeTransition.opacity')),
      );
    case 'FilterChip':
      return FilterChip(
        avatar: _child(props['avatar'], children),
        label: _child(props['label'], children)!,
        labelStyle: _textStyle(props['labelStyle'], theme),
        labelPadding: _insets(props['labelPadding']),
        onSelected: (_) {},
        deleteIcon: _child(props['deleteIcon'], children),
        deleteIconColor: _color(props['deleteIconColor'], theme),
        deleteButtonTooltipMessage: (_str(props['deleteButtonTooltipMessage']) ?? ''),
        pressElevation: _double(props['pressElevation']),
        disabledColor: _color(props['disabledColor'], theme),
        selectedColor: _color(props['selectedColor'], theme),
        tooltip: (_str(props['tooltip']) ?? ''),
        backgroundColor: _color(props['backgroundColor'], theme),
        padding: _insets(props['padding']),
        elevation: _double(props['elevation']),
        shadowColor: _color(props['shadowColor'], theme),
        surfaceTintColor: _color(props['surfaceTintColor'], theme),
        selectedShadowColor: _color(props['selectedShadowColor'], theme),
        showCheckmark: _bool(props['showCheckmark']),
        checkmarkColor: _color(props['checkmarkColor'], theme),
        avatarBoxConstraints: _constraints(props['avatarBoxConstraints']),
        deleteIconBoxConstraints: _constraints(props['deleteIconBoxConstraints']),
      );
    case 'Flex':
      return Flex(
        direction: _enum(Axis.values, props['direction'])!,
        textDirection: _enum(TextDirection.values, props['textDirection']),
      );
    case 'FlexibleSpaceBar':
      return FlexibleSpaceBar(
        title: _child(props['title'], children),
        background: _child(props['background'], children),
        centerTitle: _bool(props['centerTitle']),
        titlePadding: _insets(props['titlePadding']),
      );
    case 'FloatingActionButton':
      return FloatingActionButton(
        child: _child(props['child'], children),
        tooltip: (_str(props['tooltip']) ?? ''),
        foregroundColor: _color(props['foregroundColor'], theme),
        backgroundColor: _color(props['backgroundColor'], theme),
        focusColor: _color(props['focusColor'], theme),
        hoverColor: _color(props['hoverColor'], theme),
        splashColor: _color(props['splashColor'], theme),
        elevation: _double(props['elevation']),
        focusElevation: _double(props['focusElevation']),
        hoverElevation: _double(props['hoverElevation']),
        highlightElevation: _double(props['highlightElevation']),
        disabledElevation: _double(props['disabledElevation']),
        onPressed: () {},
        enableFeedback: _bool(props['enableFeedback']),
      );
    case 'Flow':
      return Flow(
        delegate: (throw UnimplementedError('tb: unsupported Flow.delegate')),
      );
    case 'FlutterLogo':
      return FlutterLogo(
        size: _double(props['size']),
      );
    case 'Focus':
      return Focus(
        child: _child(props['child'], children)!,
        canRequestFocus: _bool(props['canRequestFocus']),
        skipTraversal: _bool(props['skipTraversal']),
        descendantsAreFocusable: _bool(props['descendantsAreFocusable']),
        descendantsAreTraversable: _bool(props['descendantsAreTraversable']),
        debugLabel: (_str(props['debugLabel']) ?? ''),
      );
    case 'FocusTraversalGroup':
      return FocusTraversalGroup(
        child: _child(props['child'], children)!,
      );
    case 'FocusableActionDetector':
      return FocusableActionDetector(
        child: _child(props['child'], children)!,
      );
    case 'Form':
      return Form(
        child: _child(props['child'], children)!,
        canPop: _bool(props['canPop']),
      );
    case 'FormField':
      return FormField(
        builder: (throw UnimplementedError('tb: unsupported FormField.builder')),
        forceErrorText: (_str(props['forceErrorText']) ?? ''),
        restorationId: (_str(props['restorationId']) ?? ''),
      );
    case 'FractionalTranslation':
      return FractionalTranslation(
        translation: (throw UnimplementedError('tb: unsupported FractionalTranslation.translation')),
      );
    case 'FractionallySizedBox':
      return FractionallySizedBox(
        widthFactor: _double(props['widthFactor']),
        heightFactor: _double(props['heightFactor']),
      );
    case 'FutureBuilder':
      return FutureBuilder(
        future: (throw UnimplementedError('tb: unsupported FutureBuilder.future')),
        builder: (throw UnimplementedError('tb: unsupported FutureBuilder.builder')),
      );
    case 'GestureDetector':
      return GestureDetector(
        child: _child(props['child'], children),
      );
    case 'GlowingOverscrollIndicator':
      return GlowingOverscrollIndicator(
        axisDirection: (throw UnimplementedError('tb: unsupported GlowingOverscrollIndicator.axisDirection')),
        color: _color(props['color'], theme)!,
        child: _child(props['child'], children),
      );
    case 'GridPaper':
      return GridPaper(
        child: _child(props['child'], children),
      );
    case 'GridTile':
      return GridTile(
        header: _child(props['header'], children),
        footer: _child(props['footer'], children),
        child: _child(props['child'], children)!,
      );
    case 'GridTileBar':
      return GridTileBar(
        backgroundColor: _color(props['backgroundColor'], theme),
        leading: _child(props['leading'], children),
        title: _child(props['title'], children),
        subtitle: _child(props['subtitle'], children),
        trailing: _child(props['trailing'], children),
      );
    case 'Hero':
      return Hero(
        tag: (throw UnimplementedError('tb: unsupported Hero.tag')),
        child: _child(props['child'], children)!,
      );
    case 'HeroMode':
      return HeroMode(
        child: _child(props['child'], children)!,
      );
    case 'HtmlElementView':
      return HtmlElementView(
        viewType: (_str(props['viewType']) ?? '')!,
      );
    case 'Icon':
      return Icon(
        _iconData(props['icon']),
        size: _double(props['size']),
        fill: _double(props['fill']),
        weight: _double(props['weight']),
        grade: _double(props['grade']),
        opticalSize: _double(props['opticalSize']),
        color: _color(props['color'], theme),
        semanticLabel: (_str(props['semanticLabel']) ?? ''),
        textDirection: _enum(TextDirection.values, props['textDirection']),
        applyTextScaling: _bool(props['applyTextScaling']),
        fontWeight: _fontWeight(props['fontWeight']),
      );
    case 'IconButton':
      return IconButton(
        iconSize: _double(props['iconSize']),
        padding: _insets(props['padding']),
        alignment: _alignment(props['alignment']),
        splashRadius: _double(props['splashRadius']),
        color: _color(props['color'], theme),
        focusColor: _color(props['focusColor'], theme),
        hoverColor: _color(props['hoverColor'], theme),
        highlightColor: _color(props['highlightColor'], theme),
        splashColor: _color(props['splashColor'], theme),
        disabledColor: _color(props['disabledColor'], theme),
        onPressed: () {},
        tooltip: (_str(props['tooltip']) ?? ''),
        enableFeedback: _bool(props['enableFeedback']),
        constraints: _constraints(props['constraints']),
        isSelected: _bool(props['isSelected']),
        selectedIcon: _child(props['selectedIcon'], children),
        icon: _child(props['icon'], children)!,
      );
    case 'IgnorePointer':
      return IgnorePointer(
        ignoringSemantics: _bool(props['ignoringSemantics']),
      );
    case 'Image':
      return Image(
        image: (throw UnimplementedError('tb: unsupported Image.image')),
        semanticLabel: (_str(props['semanticLabel']) ?? ''),
        width: _double(props['width']),
        height: _double(props['height']),
        color: _color(props['color'], theme),
        fit: _enum(BoxFit.values, props['fit']),
      );
    case 'ImageFiltered':
      return ImageFiltered(
        imageFilter: (throw UnimplementedError('tb: unsupported ImageFiltered.imageFilter')),
      );
    case 'IndexedSemantics':
      return IndexedSemantics(
        index: _int(props['index'])!,
      );
    case 'IndexedStack':
      return IndexedStack(
        textDirection: _enum(TextDirection.values, props['textDirection']),
        index: _int(props['index']),
      );
    case 'Ink':
      return Ink(
        padding: _insets(props['padding']),
        color: _color(props['color'], theme),
        width: _double(props['width']),
        height: _double(props['height']),
        child: _child(props['child'], children),
      );
    case 'InkResponse':
      return InkResponse(
        child: _child(props['child'], children),
        radius: _double(props['radius']),
        borderRadius: _radius(props['borderRadius']),
        focusColor: _color(props['focusColor'], theme),
        hoverColor: _color(props['hoverColor'], theme),
        highlightColor: _color(props['highlightColor'], theme),
        splashColor: _color(props['splashColor'], theme),
        hoverDuration: _duration(props['hoverDuration']),
      );
    case 'InputChip':
      return InputChip(
        avatar: _child(props['avatar'], children),
        label: _child(props['label'], children)!,
        labelStyle: _textStyle(props['labelStyle'], theme),
        labelPadding: _insets(props['labelPadding']),
        deleteIcon: _child(props['deleteIcon'], children),
        deleteIconColor: _color(props['deleteIconColor'], theme),
        deleteButtonTooltipMessage: (_str(props['deleteButtonTooltipMessage']) ?? ''),
        pressElevation: _double(props['pressElevation']),
        disabledColor: _color(props['disabledColor'], theme),
        selectedColor: _color(props['selectedColor'], theme),
        tooltip: (_str(props['tooltip']) ?? ''),
        backgroundColor: _color(props['backgroundColor'], theme),
        padding: _insets(props['padding']),
        elevation: _double(props['elevation']),
        shadowColor: _color(props['shadowColor'], theme),
        surfaceTintColor: _color(props['surfaceTintColor'], theme),
        selectedShadowColor: _color(props['selectedShadowColor'], theme),
        showCheckmark: _bool(props['showCheckmark']),
        checkmarkColor: _color(props['checkmarkColor'], theme),
        avatarBoxConstraints: _constraints(props['avatarBoxConstraints']),
        deleteIconBoxConstraints: _constraints(props['deleteIconBoxConstraints']),
      );
    case 'InputDatePickerFormField':
      return InputDatePickerFormField(
        firstDate: (throw UnimplementedError('tb: unsupported InputDatePickerFormField.firstDate')),
        lastDate: (throw UnimplementedError('tb: unsupported InputDatePickerFormField.lastDate')),
        errorFormatText: (_str(props['errorFormatText']) ?? ''),
        errorInvalidText: (_str(props['errorInvalidText']) ?? ''),
        fieldHintText: (_str(props['fieldHintText']) ?? ''),
        fieldLabelText: (_str(props['fieldLabelText']) ?? ''),
      );
    case 'InputDecorator':
      return InputDecorator(
        decoration: (throw UnimplementedError('tb: unsupported InputDecorator.decoration')),
        baseStyle: _textStyle(props['baseStyle'], theme),
        textAlign: _enum(TextAlign.values, props['textAlign']),
        child: _child(props['child'], children),
      );
    case 'IntrinsicWidth':
      return IntrinsicWidth(
        stepWidth: _double(props['stepWidth']),
        stepHeight: _double(props['stepHeight']),
      );
    case 'KeyboardListener':
      return KeyboardListener(
        focusNode: (throw UnimplementedError('tb: unsupported KeyboardListener.focusNode')),
        child: _child(props['child'], children)!,
      );
    case 'KeyedSubtree':
      return KeyedSubtree(
        child: _child(props['child'], children)!,
      );
    case 'LicensePage':
      return LicensePage(
        applicationName: (_str(props['applicationName']) ?? ''),
        applicationVersion: (_str(props['applicationVersion']) ?? ''),
        applicationIcon: _child(props['applicationIcon'], children),
        applicationLegalese: (_str(props['applicationLegalese']) ?? ''),
      );
    case 'ListTile':
      return ListTile(
        leading: _child(props['leading'], children),
        title: _child(props['title'], children),
        subtitle: _child(props['subtitle'], children),
        trailing: _child(props['trailing'], children),
        isThreeLine: _bool(props['isThreeLine']),
        dense: _bool(props['dense']),
        selectedColor: _color(props['selectedColor'], theme),
        iconColor: _color(props['iconColor'], theme),
        textColor: _color(props['textColor'], theme),
        titleTextStyle: _textStyle(props['titleTextStyle'], theme),
        subtitleTextStyle: _textStyle(props['subtitleTextStyle'], theme),
        leadingAndTrailingTextStyle: _textStyle(props['leadingAndTrailingTextStyle'], theme),
        contentPadding: _insets(props['contentPadding']),
        focusColor: _color(props['focusColor'], theme),
        hoverColor: _color(props['hoverColor'], theme),
        splashColor: _color(props['splashColor'], theme),
        tileColor: _color(props['tileColor'], theme),
        selectedTileColor: _color(props['selectedTileColor'], theme),
        enableFeedback: _bool(props['enableFeedback']),
        horizontalTitleGap: _double(props['horizontalTitleGap']),
        minVerticalPadding: _double(props['minVerticalPadding']),
        minLeadingWidth: _double(props['minLeadingWidth']),
        minTileHeight: _double(props['minTileHeight']),
      );
    case 'ListWheelScrollView':
      return ListWheelScrollView(
        itemExtent: _double(props['itemExtent'])!,
        restorationId: (_str(props['restorationId']) ?? ''),
        children: _children(props['children'], children)!,
      );
    case 'ListWheelViewport':
      return ListWheelViewport(
        itemExtent: _double(props['itemExtent'])!,
        offset: (throw UnimplementedError('tb: unsupported ListWheelViewport.offset')),
        childDelegate: (throw UnimplementedError('tb: unsupported ListWheelViewport.childDelegate')),
      );
    case 'Localizations':
      return Localizations(
        locale: (throw UnimplementedError('tb: unsupported Localizations.locale')),
        delegates: (throw UnimplementedError('tb: unsupported Localizations.delegates')),
        child: _child(props['child'], children),
      );
    case 'Material':
      return Material(
        color: _color(props['color'], theme),
        shadowColor: _color(props['shadowColor'], theme),
        surfaceTintColor: _color(props['surfaceTintColor'], theme),
        textStyle: _textStyle(props['textStyle'], theme),
        child: _child(props['child'], children),
      );
    case 'MaterialApp':
      return MaterialApp(
        home: _child(props['home'], children),
        initialRoute: (_str(props['initialRoute']) ?? ''),
        title: (_str(props['title']) ?? ''),
        color: _color(props['color'], theme),
        restorationScopeId: (_str(props['restorationScopeId']) ?? ''),
      );
    case 'MaterialBanner':
      return MaterialBanner(
        content: _child(props['content'], children)!,
        contentTextStyle: _textStyle(props['contentTextStyle'], theme),
        actions: _children(props['actions'], children)!,
        elevation: _double(props['elevation']),
        leading: _child(props['leading'], children),
        backgroundColor: _color(props['backgroundColor'], theme),
        surfaceTintColor: _color(props['surfaceTintColor'], theme),
        shadowColor: _color(props['shadowColor'], theme),
        dividerColor: _color(props['dividerColor'], theme),
        padding: _insets(props['padding']),
        margin: _insets(props['margin']),
        leadingPadding: _insets(props['leadingPadding']),
      );
    case 'MaterialButton':
      return MaterialButton(
        onPressed: () {},
        textColor: _color(props['textColor'], theme),
        disabledTextColor: _color(props['disabledTextColor'], theme),
        color: _color(props['color'], theme),
        disabledColor: _color(props['disabledColor'], theme),
        focusColor: _color(props['focusColor'], theme),
        hoverColor: _color(props['hoverColor'], theme),
        highlightColor: _color(props['highlightColor'], theme),
        splashColor: _color(props['splashColor'], theme),
        elevation: _double(props['elevation']),
        focusElevation: _double(props['focusElevation']),
        hoverElevation: _double(props['hoverElevation']),
        highlightElevation: _double(props['highlightElevation']),
        disabledElevation: _double(props['disabledElevation']),
        padding: _insets(props['padding']),
        animationDuration: _duration(props['animationDuration']),
        minWidth: _double(props['minWidth']),
        height: _double(props['height']),
        child: _child(props['child'], children),
      );
    case 'MatrixTransition':
      return MatrixTransition(
        animation: (throw UnimplementedError('tb: unsupported MatrixTransition.animation')),
        onTransform: (throw UnimplementedError('tb: unsupported MatrixTransition.onTransform')),
        child: _child(props['child'], children),
      );
    case 'MenuAnchor':
      return MenuAnchor(
        reservedPadding: _insets(props['reservedPadding']),
        menuChildren: _children(props['menuChildren'], children)!,
        child: _child(props['child'], children),
      );
    case 'MenuBar':
      return MenuBar(
        children: _children(props['children'], children)!,
      );
    case 'MenuItemButton':
      return MenuItemButton(
        semanticsLabel: (_str(props['semanticsLabel']) ?? ''),
        leadingIcon: _child(props['leadingIcon'], children),
        trailingIcon: _child(props['trailingIcon'], children),
        child: _child(props['child'], children),
      );
    case 'MergeableMaterial':
      return MergeableMaterial(
        dividerColor: _color(props['dividerColor'], theme),
      );
    case 'ModalBarrier':
      return ModalBarrier(
        color: _color(props['color'], theme),
        semanticsLabel: (_str(props['semanticsLabel']) ?? ''),
        barrierSemanticsDismissible: _bool(props['barrierSemanticsDismissible']),
        semanticsOnTapHint: (_str(props['semanticsOnTapHint']) ?? ''),
      );
    case 'NavigationBar':
      return NavigationBar(
        animationDuration: _duration(props['animationDuration']),
        destinations: _children(props['destinations'], children)!,
        backgroundColor: _color(props['backgroundColor'], theme),
        elevation: _double(props['elevation']),
        shadowColor: _color(props['shadowColor'], theme),
        surfaceTintColor: _color(props['surfaceTintColor'], theme),
        indicatorColor: _color(props['indicatorColor'], theme),
        height: _double(props['height']),
        labelPadding: _insets(props['labelPadding']),
      );
    case 'NavigationDestination':
      return NavigationDestination(
        icon: _child(props['icon'], children)!,
        selectedIcon: _child(props['selectedIcon'], children),
        label: (_str(props['label']) ?? '')!,
        tooltip: (_str(props['tooltip']) ?? ''),
      );
    case 'NavigationDrawer':
      return NavigationDrawer(
        children: _children(props['children'], children)!,
        header: _child(props['header'], children),
        footer: _child(props['footer'], children),
        backgroundColor: _color(props['backgroundColor'], theme),
        shadowColor: _color(props['shadowColor'], theme),
        surfaceTintColor: _color(props['surfaceTintColor'], theme),
        elevation: _double(props['elevation']),
        indicatorColor: _color(props['indicatorColor'], theme),
        selectedIndex: _int(props['selectedIndex']),
      );
    case 'NavigationDrawerDestination':
      return NavigationDrawerDestination(
        backgroundColor: _color(props['backgroundColor'], theme),
        icon: _child(props['icon'], children)!,
        selectedIcon: _child(props['selectedIcon'], children),
        label: _child(props['label'], children)!,
      );
    case 'NavigationIndicator':
      return NavigationIndicator(
        animation: (throw UnimplementedError('tb: unsupported NavigationIndicator.animation')),
        color: _color(props['color'], theme),
      );
    case 'NavigationRail':
      return NavigationRail(
        backgroundColor: _color(props['backgroundColor'], theme),
        leading: _child(props['leading'], children),
        trailing: _child(props['trailing'], children),
        destinations: (throw UnimplementedError('tb: unsupported NavigationRail.destinations')),
        selectedIndex: _int(props['selectedIndex']),
        elevation: _double(props['elevation']),
        groupAlignment: _double(props['groupAlignment']),
        unselectedLabelTextStyle: _textStyle(props['unselectedLabelTextStyle'], theme),
        selectedLabelTextStyle: _textStyle(props['selectedLabelTextStyle'], theme),
        minWidth: _double(props['minWidth']),
        minExtendedWidth: _double(props['minExtendedWidth']),
        useIndicator: _bool(props['useIndicator']),
        indicatorColor: _color(props['indicatorColor'], theme),
      );
    case 'NavigationToolbar':
      return NavigationToolbar(
        leading: _child(props['leading'], children),
        middle: _child(props['middle'], children),
        trailing: _child(props['trailing'], children),
      );
    case 'Navigator':
      return Navigator(
        initialRoute: (_str(props['initialRoute']) ?? ''),
        restorationScopeId: (_str(props['restorationScopeId']) ?? ''),
      );
    case 'NavigatorPopHandler':
      return NavigatorPopHandler(
        child: _child(props['child'], children)!,
      );
    case 'NestedScrollView':
      return NestedScrollView(
        headerSliverBuilder: (throw UnimplementedError('tb: unsupported NestedScrollView.headerSliverBuilder')),
        body: _child(props['body'], children)!,
        restorationId: (_str(props['restorationId']) ?? ''),
      );
    case 'Opacity':
      return Opacity(
        opacity: _double(props['opacity'])!,
      );
    case 'OrientationBuilder':
      return OrientationBuilder(
        builder: (throw UnimplementedError('tb: unsupported OrientationBuilder.builder')),
      );
    case 'OverflowBar':
      return OverflowBar(
        alignment: _enum(MainAxisAlignment.values, props['alignment']),
        textDirection: _enum(TextDirection.values, props['textDirection']),
      );
    case 'OverflowBox':
      return OverflowBox(
        minWidth: _double(props['minWidth']),
        maxWidth: _double(props['maxWidth']),
        minHeight: _double(props['minHeight']),
        maxHeight: _double(props['maxHeight']),
      );
    case 'OverlayPortal':
      return OverlayPortal(
        controller: (throw UnimplementedError('tb: unsupported OverlayPortal.controller')),
        overlayChildBuilder: (throw UnimplementedError('tb: unsupported OverlayPortal.overlayChildBuilder')),
        child: _child(props['child'], children),
      );
    case 'Padding':
      return Padding(
        padding: _insets(props['padding'])!,
      );
    case 'PageStorage':
      return PageStorage(
        bucket: (throw UnimplementedError('tb: unsupported PageStorage.bucket')),
        child: _child(props['child'], children)!,
      );
    case 'PageView':
      return PageView(
        restorationId: (_str(props['restorationId']) ?? ''),
      );
    case 'PaginatedDataTable':
      return PaginatedDataTable(
        header: _child(props['header'], children),
        actions: _children(props['actions'], children),
        columns: (throw UnimplementedError('tb: unsupported PaginatedDataTable.columns')),
        sortColumnIndex: _int(props['sortColumnIndex']),
        dataRowHeight: _double(props['dataRowHeight']),
        dataRowMinHeight: _double(props['dataRowMinHeight']),
        dataRowMaxHeight: _double(props['dataRowMaxHeight']),
        initialFirstRowIndex: _int(props['initialFirstRowIndex']),
        arrowHeadColor: _color(props['arrowHeadColor'], theme),
        source: (throw UnimplementedError('tb: unsupported PaginatedDataTable.source')),
        checkboxHorizontalMargin: _double(props['checkboxHorizontalMargin']),
        primary: _bool(props['primary']),
        dividerThickness: _double(props['dividerThickness']),
      );
    case 'PhysicalModel':
      return PhysicalModel(
        borderRadius: _radius(props['borderRadius']),
        color: _color(props['color'], theme)!,
      );
    case 'PhysicalShape':
      return PhysicalShape(
        clipper: (throw UnimplementedError('tb: unsupported PhysicalShape.clipper')),
        color: _color(props['color'], theme)!,
      );
    case 'Placeholder':
      return Placeholder(
        child: _child(props['child'], children),
      );
    case 'PlatformMenuBar':
      return PlatformMenuBar(
        menus: (throw UnimplementedError('tb: unsupported PlatformMenuBar.menus')),
        child: _child(props['child'], children),
      );
    case 'PlatformSelectableRegionContextMenu':
      return PlatformSelectableRegionContextMenu(
        child: _child(props['child'], children)!,
      );
    case 'PlatformViewLink':
      return PlatformViewLink(
        surfaceFactory: (throw UnimplementedError('tb: unsupported PlatformViewLink.surfaceFactory')),
        onCreatePlatformView: (throw UnimplementedError('tb: unsupported PlatformViewLink.onCreatePlatformView')),
        viewType: (_str(props['viewType']) ?? '')!,
      );
    case 'PlatformViewSurface':
      return PlatformViewSurface(
        controller: (throw UnimplementedError('tb: unsupported PlatformViewSurface.controller')),
        hitTestBehavior: (throw UnimplementedError('tb: unsupported PlatformViewSurface.hitTestBehavior')),
        gestureRecognizers: (throw UnimplementedError('tb: unsupported PlatformViewSurface.gestureRecognizers')),
      );
    case 'PopScope':
      return PopScope(
        child: _child(props['child'], children)!,
      );
    case 'PopupMenuButton':
      return PopupMenuButton(
        itemBuilder: (throw UnimplementedError('tb: unsupported PopupMenuButton.itemBuilder')),
        tooltip: (_str(props['tooltip']) ?? ''),
        elevation: _double(props['elevation']),
        shadowColor: _color(props['shadowColor'], theme),
        surfaceTintColor: _color(props['surfaceTintColor'], theme),
        menuPadding: _insets(props['menuPadding']),
        child: _child(props['child'], children),
        borderRadius: _radius(props['borderRadius']),
        splashRadius: _double(props['splashRadius']),
        icon: _child(props['icon'], children),
        iconSize: _double(props['iconSize']),
        color: _color(props['color'], theme),
        iconColor: _color(props['iconColor'], theme),
        enableFeedback: _bool(props['enableFeedback']),
        constraints: _constraints(props['constraints']),
        requestFocus: _bool(props['requestFocus']),
      );
    case 'PositionedDirectional':
      return PositionedDirectional(
        start: _double(props['start']),
        top: _double(props['top']),
        end: _double(props['end']),
        bottom: _double(props['bottom']),
        width: _double(props['width']),
        height: _double(props['height']),
        child: _child(props['child'], children)!,
      );
    case 'PositionedTransition':
      return PositionedTransition(
        rect: (throw UnimplementedError('tb: unsupported PositionedTransition.rect')),
        child: _child(props['child'], children)!,
      );
    case 'PreferredSize':
      return PreferredSize(
        preferredSize: (throw UnimplementedError('tb: unsupported PreferredSize.preferredSize')),
        child: _child(props['child'], children)!,
      );
    case 'Radio':
      return Radio(
        value: (throw UnimplementedError('tb: unsupported Radio.value')),
        activeColor: _color(props['activeColor'], theme),
        focusColor: _color(props['focusColor'], theme),
        hoverColor: _color(props['hoverColor'], theme),
        splashRadius: _double(props['splashRadius']),
        enabled: _bool(props['enabled']),
      );
    case 'RadioGroup':
      return RadioGroup(
        onChanged: (_) {},
        child: _child(props['child'], children)!,
      );
    case 'RadioListTile':
      return RadioListTile(
        value: (throw UnimplementedError('tb: unsupported RadioListTile.value')),
        activeColor: _color(props['activeColor'], theme),
        hoverColor: _color(props['hoverColor'], theme),
        splashRadius: _double(props['splashRadius']),
        title: _child(props['title'], children),
        subtitle: _child(props['subtitle'], children),
        isThreeLine: _bool(props['isThreeLine']),
        dense: _bool(props['dense']),
        secondary: _child(props['secondary'], children),
        contentPadding: _insets(props['contentPadding']),
        tileColor: _color(props['tileColor'], theme),
        selectedTileColor: _color(props['selectedTileColor'], theme),
        enableFeedback: _bool(props['enableFeedback']),
        enabled: _bool(props['enabled']),
      );
    case 'RadioMenuButton':
      return RadioMenuButton(
        value: (throw UnimplementedError('tb: unsupported RadioMenuButton.value')),
        groupValue: (throw UnimplementedError('tb: unsupported RadioMenuButton.groupValue')),
        onChanged: (_) {},
        trailingIcon: _child(props['trailingIcon'], children),
        child: _child(props['child'], children),
      );
    case 'RangeSlider':
      return RangeSlider(
        values: (throw UnimplementedError('tb: unsupported RangeSlider.values')),
        onChanged: (_) {},
        divisions: _int(props['divisions']),
        activeColor: _color(props['activeColor'], theme),
        inactiveColor: _color(props['inactiveColor'], theme),
        padding: _insets(props['padding']),
        year2023: _bool(props['year2023']),
      );
    case 'RawAutocomplete':
      return RawAutocomplete(
        optionsViewBuilder: (throw UnimplementedError('tb: unsupported RawAutocomplete.optionsViewBuilder')),
        optionsBuilder: (throw UnimplementedError('tb: unsupported RawAutocomplete.optionsBuilder')),
      );
    case 'RawChip':
      return RawChip(
        avatar: _child(props['avatar'], children),
        label: _child(props['label'], children)!,
        labelStyle: _textStyle(props['labelStyle'], theme),
        padding: _insets(props['padding']),
        labelPadding: _insets(props['labelPadding']),
        deleteIcon: _child(props['deleteIcon'], children),
        deleteIconColor: _color(props['deleteIconColor'], theme),
        deleteButtonTooltipMessage: (_str(props['deleteButtonTooltipMessage']) ?? ''),
        pressElevation: _double(props['pressElevation']),
        disabledColor: _color(props['disabledColor'], theme),
        selectedColor: _color(props['selectedColor'], theme),
        tooltip: (_str(props['tooltip']) ?? ''),
        backgroundColor: _color(props['backgroundColor'], theme),
        elevation: _double(props['elevation']),
        shadowColor: _color(props['shadowColor'], theme),
        surfaceTintColor: _color(props['surfaceTintColor'], theme),
        selectedShadowColor: _color(props['selectedShadowColor'], theme),
        showCheckmark: _bool(props['showCheckmark']),
        checkmarkColor: _color(props['checkmarkColor'], theme),
        avatarBoxConstraints: _constraints(props['avatarBoxConstraints']),
        deleteIconBoxConstraints: _constraints(props['deleteIconBoxConstraints']),
      );
    case 'RawImage':
      return RawImage(
        debugImageLabel: (_str(props['debugImageLabel']) ?? ''),
        width: _double(props['width']),
        height: _double(props['height']),
        color: _color(props['color'], theme),
        fit: _enum(BoxFit.values, props['fit']),
      );
    case 'RawKeyboardListener':
      return RawKeyboardListener(
        focusNode: (throw UnimplementedError('tb: unsupported RawKeyboardListener.focusNode')),
        child: _child(props['child'], children)!,
      );
    case 'RawMagnifier':
      return RawMagnifier(
        child: _child(props['child'], children),
        size: (throw UnimplementedError('tb: unsupported RawMagnifier.size')),
      );
    case 'RawMaterialButton':
      return RawMaterialButton(
        onPressed: () {},
        textStyle: _textStyle(props['textStyle'], theme),
        fillColor: _color(props['fillColor'], theme),
        focusColor: _color(props['focusColor'], theme),
        hoverColor: _color(props['hoverColor'], theme),
        highlightColor: _color(props['highlightColor'], theme),
        splashColor: _color(props['splashColor'], theme),
        child: _child(props['child'], children),
      );
    case 'RawMenuAnchor':
      return RawMenuAnchor(
        controller: (throw UnimplementedError('tb: unsupported RawMenuAnchor.controller')),
        overlayBuilder: (throw UnimplementedError('tb: unsupported RawMenuAnchor.overlayBuilder')),
        child: _child(props['child'], children),
      );
    case 'RawMenuAnchorGroup':
      return RawMenuAnchorGroup(
        child: _child(props['child'], children)!,
        controller: (throw UnimplementedError('tb: unsupported RawMenuAnchorGroup.controller')),
      );
    case 'RawRadio':
      return RawRadio(
        value: (throw UnimplementedError('tb: unsupported RawRadio.value')),
        mouseCursor: (throw UnimplementedError('tb: unsupported RawRadio.mouseCursor')),
        toggleable: _bool(props['toggleable'])!,
        focusNode: (throw UnimplementedError('tb: unsupported RawRadio.focusNode')),
        autofocus: _bool(props['autofocus'])!,
        groupRegistry: (throw UnimplementedError('tb: unsupported RawRadio.groupRegistry')),
        enabled: _bool(props['enabled'])!,
        builder: (throw UnimplementedError('tb: unsupported RawRadio.builder')),
      );
    case 'RawScrollbar':
      return RawScrollbar(
        child: _child(props['child'], children)!,
        thumbVisibility: _bool(props['thumbVisibility']),
        thickness: _double(props['thickness']),
        thumbColor: _color(props['thumbColor'], theme),
        minOverscrollLength: _double(props['minOverscrollLength']),
        trackVisibility: _bool(props['trackVisibility']),
        trackColor: _color(props['trackColor'], theme),
        trackBorderColor: _color(props['trackBorderColor'], theme),
        interactive: _bool(props['interactive']),
        padding: _insets(props['padding']),
      );
    case 'RawView':
      return RawView(
        view: (throw UnimplementedError('tb: unsupported RawView.view')),
        child: _child(props['child'], children)!,
      );
    case 'RefreshIndicator':
      return RefreshIndicator(
        child: _child(props['child'], children)!,
        onRefresh: (throw UnimplementedError('tb: unsupported RefreshIndicator.onRefresh')),
        color: _color(props['color'], theme),
        backgroundColor: _color(props['backgroundColor'], theme),
        semanticsLabel: (_str(props['semanticsLabel']) ?? ''),
        semanticsValue: (_str(props['semanticsValue']) ?? ''),
      );
    case 'RelativePositionedTransition':
      return RelativePositionedTransition(
        rect: (throw UnimplementedError('tb: unsupported RelativePositionedTransition.rect')),
        size: (throw UnimplementedError('tb: unsupported RelativePositionedTransition.size')),
        child: _child(props['child'], children)!,
      );
    case 'RenderObjectToWidgetAdapter':
      return RenderObjectToWidgetAdapter(
        child: _child(props['child'], children),
        container: (throw UnimplementedError('tb: unsupported RenderObjectToWidgetAdapter.container')),
        debugShortDescription: (_str(props['debugShortDescription']) ?? ''),
      );
    case 'ReorderableDragStartListener':
      return ReorderableDragStartListener(
        child: _child(props['child'], children)!,
        index: _int(props['index'])!,
      );
    case 'ReorderableList':
      return ReorderableList(
        itemBuilder: (throw UnimplementedError('tb: unsupported ReorderableList.itemBuilder')),
        itemCount: _int(props['itemCount'])!,
        onReorder: (throw UnimplementedError('tb: unsupported ReorderableList.onReorder')),
        itemExtent: _double(props['itemExtent']),
        prototypeItem: _child(props['prototypeItem'], children),
        padding: _insets(props['padding']),
        primary: _bool(props['primary']),
        cacheExtent: _double(props['cacheExtent']),
        restorationId: (_str(props['restorationId']) ?? ''),
        autoScrollerVelocityScalar: _double(props['autoScrollerVelocityScalar']),
      );
    case 'ReorderableListView':
      return ReorderableListView(
        children: _children(props['children'], children)!,
        onReorder: (throw UnimplementedError('tb: unsupported ReorderableListView.onReorder')),
        itemExtent: _double(props['itemExtent']),
        prototypeItem: _child(props['prototypeItem'], children),
        padding: _insets(props['padding']),
        header: _child(props['header'], children),
        footer: _child(props['footer'], children),
        primary: _bool(props['primary']),
        cacheExtent: _double(props['cacheExtent']),
        restorationId: (_str(props['restorationId']) ?? ''),
        autoScrollerVelocityScalar: _double(props['autoScrollerVelocityScalar']),
      );
    case 'RestorationScope':
      return RestorationScope(
        restorationId: (_str(props['restorationId']) ?? ''),
        child: _child(props['child'], children)!,
      );
    case 'RichText':
      return RichText(
        text: (throw UnimplementedError('tb: unsupported RichText.text')),
        textDirection: _enum(TextDirection.values, props['textDirection']),
        textScaleFactor: props['textScaleFactor'] == null ? 1.0 : _double(props['textScaleFactor'])!,
        maxLines: _int(props['maxLines']),
        selectionColor: _color(props['selectionColor'], theme),
      );
    case 'RootRestorationScope':
      return RootRestorationScope(
        restorationId: (_str(props['restorationId']) ?? ''),
        child: _child(props['child'], children)!,
      );
    case 'RootWidget':
      return RootWidget(
        child: _child(props['child'], children),
        debugShortDescription: (_str(props['debugShortDescription']) ?? ''),
      );
    case 'RotatedBox':
      return RotatedBox(
        quarterTurns: _int(props['quarterTurns'])!,
      );
    case 'Router':
      return Router(
        routerDelegate: (throw UnimplementedError('tb: unsupported Router.routerDelegate')),
        restorationScopeId: (_str(props['restorationScopeId']) ?? ''),
      );
    case 'SafeArea':
      return SafeArea(
        child: _child(props['child'], children)!,
      );
    case 'Scaffold':
      return Scaffold(
        body: _child(props['body'], children),
        floatingActionButton: _child(props['floatingActionButton'], children),
        persistentFooterButtons: _children(props['persistentFooterButtons'], children),
        drawer: _child(props['drawer'], children),
        endDrawer: _child(props['endDrawer'], children),
        bottomNavigationBar: _child(props['bottomNavigationBar'], children),
        bottomSheet: _child(props['bottomSheet'], children),
        backgroundColor: _color(props['backgroundColor'], theme),
        resizeToAvoidBottomInset: _bool(props['resizeToAvoidBottomInset']),
        drawerScrimColor: _color(props['drawerScrimColor'], theme),
        drawerEdgeDragWidth: _double(props['drawerEdgeDragWidth']),
        restorationId: (_str(props['restorationId']) ?? ''),
      );
    case 'ScaffoldMessenger':
      return ScaffoldMessenger(
        child: _child(props['child'], children)!,
      );
    case 'ScrollNotificationObserver':
      return ScrollNotificationObserver(
        child: _child(props['child'], children)!,
      );
    case 'Scrollable':
      return Scrollable(
        viewportBuilder: (throw UnimplementedError('tb: unsupported Scrollable.viewportBuilder')),
        semanticChildCount: _int(props['semanticChildCount']),
        restorationId: (_str(props['restorationId']) ?? ''),
      );
    case 'Scrollbar':
      return Scrollbar(
        child: _child(props['child'], children)!,
        thumbVisibility: _bool(props['thumbVisibility']),
        trackVisibility: _bool(props['trackVisibility']),
        thickness: _double(props['thickness']),
        interactive: _bool(props['interactive']),
      );
    case 'SearchAnchor':
      return SearchAnchor(
        isFullScreen: _bool(props['isFullScreen']),
        viewLeading: _child(props['viewLeading'], children),
        viewHintText: (_str(props['viewHintText']) ?? ''),
        viewBackgroundColor: _color(props['viewBackgroundColor'], theme),
        viewElevation: _double(props['viewElevation']),
        viewSurfaceTintColor: _color(props['viewSurfaceTintColor'], theme),
        viewBarPadding: _insets(props['viewBarPadding']),
        headerHeight: _double(props['headerHeight']),
        headerTextStyle: _textStyle(props['headerTextStyle'], theme),
        headerHintStyle: _textStyle(props['headerHintStyle'], theme),
        dividerColor: _color(props['dividerColor'], theme),
        viewConstraints: _constraints(props['viewConstraints']),
        viewPadding: _insets(props['viewPadding']),
        shrinkWrap: _bool(props['shrinkWrap']),
        builder: (throw UnimplementedError('tb: unsupported SearchAnchor.builder')),
        suggestionsBuilder: (throw UnimplementedError('tb: unsupported SearchAnchor.suggestionsBuilder')),
      );
    case 'SearchBar':
      return SearchBar(
        hintText: (_str(props['hintText']) ?? ''),
        leading: _child(props['leading'], children),
        constraints: _constraints(props['constraints']),
      );
    case 'SegmentedButton':
      return SegmentedButton(
        segments: (throw UnimplementedError('tb: unsupported SegmentedButton.segments')),
        selected: (throw UnimplementedError('tb: unsupported SegmentedButton.selected')),
        expandedInsets: _insets(props['expandedInsets']),
        selectedIcon: _child(props['selectedIcon'], children),
      );
    case 'SelectableRegion':
      return SelectableRegion(
        selectionControls: (throw UnimplementedError('tb: unsupported SelectableRegion.selectionControls')),
        child: _child(props['child'], children)!,
      );
    case 'SelectableText':
      return SelectableText(
        (_str(props['data']) ?? ''),
        style: _textStyle(props['style'], theme),
        textAlign: _enum(TextAlign.values, props['textAlign']),
        textDirection: _enum(TextDirection.values, props['textDirection']),
        textScaleFactor: _double(props['textScaleFactor']),
        minLines: _int(props['minLines']),
        maxLines: _int(props['maxLines']),
        cursorHeight: _double(props['cursorHeight']),
        cursorColor: _color(props['cursorColor'], theme),
        selectionColor: _color(props['selectionColor'], theme),
        semanticsLabel: (_str(props['semanticsLabel']) ?? ''),
      );
    case 'SelectionArea':
      return SelectionArea(
        child: _child(props['child'], children)!,
      );
    case 'SelectionContainer':
      return SelectionContainer(
        delegate: (throw UnimplementedError('tb: unsupported SelectionContainer.delegate')),
        child: _child(props['child'], children)!,
      );
    case 'SelectionListener':
      return SelectionListener(
        selectionNotifier: (throw UnimplementedError('tb: unsupported SelectionListener.selectionNotifier')),
        child: _child(props['child'], children)!,
      );
    case 'SemanticsDebugger':
      return SemanticsDebugger(
        child: _child(props['child'], children)!,
      );
    case 'SensitiveContent':
      return SensitiveContent(
        sensitivity: (throw UnimplementedError('tb: unsupported SensitiveContent.sensitivity')),
        child: _child(props['child'], children)!,
      );
    case 'ShaderMask':
      return ShaderMask(
        shaderCallback: (throw UnimplementedError('tb: unsupported ShaderMask.shaderCallback')),
      );
    case 'SharedAppData':
      return SharedAppData(
        child: _child(props['child'], children)!,
      );
    case 'ShortcutRegistrar':
      return ShortcutRegistrar(
        child: _child(props['child'], children)!,
      );
    case 'Shortcuts':
      return Shortcuts(
        shortcuts: (throw UnimplementedError('tb: unsupported Shortcuts.shortcuts')),
        child: _child(props['child'], children)!,
        debugLabel: (_str(props['debugLabel']) ?? ''),
      );
    case 'ShrinkWrappingViewport':
      return ShrinkWrappingViewport(
        offset: (throw UnimplementedError('tb: unsupported ShrinkWrappingViewport.offset')),
      );
    case 'SimpleDialog':
      return SimpleDialog(
        title: _child(props['title'], children),
        titleTextStyle: _textStyle(props['titleTextStyle'], theme),
        children: _children(props['children'], children),
        backgroundColor: _color(props['backgroundColor'], theme),
        elevation: _double(props['elevation']),
        shadowColor: _color(props['shadowColor'], theme),
        surfaceTintColor: _color(props['surfaceTintColor'], theme),
        semanticLabel: (_str(props['semanticLabel']) ?? ''),
        insetPadding: _insets(props['insetPadding']),
        clipBehavior: _enum(Clip.values, props['clipBehavior']),
        alignment: _alignment(props['alignment']),
        constraints: _constraints(props['constraints']),
      );
    case 'SimpleDialogOption':
      return SimpleDialogOption(
        padding: _insets(props['padding']),
        child: _child(props['child'], children),
      );
    case 'SingleChildScrollView':
      return SingleChildScrollView(
        padding: _insets(props['padding']),
        primary: _bool(props['primary']),
        child: _child(props['child'], children),
        restorationId: (_str(props['restorationId']) ?? ''),
      );
    case 'SizeTransition':
      return SizeTransition(
        sizeFactor: (throw UnimplementedError('tb: unsupported SizeTransition.sizeFactor')),
        fixedCrossAxisSizeFactor: _double(props['fixedCrossAxisSizeFactor']),
        child: _child(props['child'], children),
      );
    case 'SizedBox':
      return SizedBox(
        width: _double(props['width']),
        height: _double(props['height']),
      );
    case 'SizedOverflowBox':
      return SizedOverflowBox(
        size: (throw UnimplementedError('tb: unsupported SizedOverflowBox.size')),
      );
    case 'SlideTransition':
      return SlideTransition(
        position: (throw UnimplementedError('tb: unsupported SlideTransition.position')),
        textDirection: _enum(TextDirection.values, props['textDirection']),
        child: _child(props['child'], children),
      );
    case 'Slider':
      return Slider(
        value: _double(props['value'])!,
        secondaryTrackValue: _double(props['secondaryTrackValue']),
        onChanged: (_) {},
        divisions: _int(props['divisions']),
        label: (_str(props['label']) ?? ''),
        activeColor: _color(props['activeColor'], theme),
        inactiveColor: _color(props['inactiveColor'], theme),
        secondaryActiveColor: _color(props['secondaryActiveColor'], theme),
        thumbColor: _color(props['thumbColor'], theme),
        padding: _insets(props['padding']),
        year2023: _bool(props['year2023']),
      );
    case 'SliverAppBar':
      return SliverAppBar(
        leading: _child(props['leading'], children),
        title: _child(props['title'], children),
        actions: _children(props['actions'], children),
        flexibleSpace: _child(props['flexibleSpace'], children),
        elevation: _double(props['elevation']),
        scrolledUnderElevation: _double(props['scrolledUnderElevation']),
        shadowColor: _color(props['shadowColor'], theme),
        surfaceTintColor: _color(props['surfaceTintColor'], theme),
        backgroundColor: _color(props['backgroundColor'], theme),
        foregroundColor: _color(props['foregroundColor'], theme),
        centerTitle: _bool(props['centerTitle']),
        titleSpacing: _double(props['titleSpacing']),
        collapsedHeight: _double(props['collapsedHeight']),
        expandedHeight: _double(props['expandedHeight']),
        leadingWidth: _double(props['leadingWidth']),
        toolbarTextStyle: _textStyle(props['toolbarTextStyle'], theme),
        titleTextStyle: _textStyle(props['titleTextStyle'], theme),
        clipBehavior: _enum(Clip.values, props['clipBehavior']),
        actionsPadding: _insets(props['actionsPadding']),
      );
    case 'SliverConstrainedCrossAxis':
      return SliverConstrainedCrossAxis(
        maxExtent: _double(props['maxExtent'])!,
        sliver: _child(props['sliver'], children)!,
      );
    case 'SliverCrossAxisExpanded':
      return SliverCrossAxisExpanded(
        flex: _int(props['flex'])!,
        sliver: _child(props['sliver'], children)!,
      );
    case 'SliverCrossAxisGroup':
      return SliverCrossAxisGroup(
        slivers: _children(props['slivers'], children)!,
      );
    case 'SliverEnsureSemantics':
      return SliverEnsureSemantics(
        sliver: _child(props['sliver'], children)!,
      );
    case 'SliverFadeTransition':
      return SliverFadeTransition(
        opacity: (throw UnimplementedError('tb: unsupported SliverFadeTransition.opacity')),
        sliver: _child(props['sliver'], children),
      );
    case 'SliverFillRemaining':
      return SliverFillRemaining(
        child: _child(props['child'], children),
      );
    case 'SliverFillViewport':
      return SliverFillViewport(
        delegate: (throw UnimplementedError('tb: unsupported SliverFillViewport.delegate')),
      );
    case 'SliverFloatingHeader':
      return SliverFloatingHeader(
        child: _child(props['child'], children)!,
      );
    case 'SliverIgnorePointer':
      return SliverIgnorePointer(
        ignoringSemantics: _bool(props['ignoringSemantics']),
        sliver: _child(props['sliver'], children),
      );
    case 'SliverMainAxisGroup':
      return SliverMainAxisGroup(
        slivers: _children(props['slivers'], children)!,
      );
    case 'SliverOffstage':
      return SliverOffstage(
        sliver: _child(props['sliver'], children),
      );
    case 'SliverOpacity':
      return SliverOpacity(
        opacity: _double(props['opacity'])!,
        sliver: _child(props['sliver'], children),
      );
    case 'SliverOverlapAbsorber':
      return SliverOverlapAbsorber(
        handle: (throw UnimplementedError('tb: unsupported SliverOverlapAbsorber.handle')),
        sliver: _child(props['sliver'], children),
      );
    case 'SliverOverlapInjector':
      return SliverOverlapInjector(
        handle: (throw UnimplementedError('tb: unsupported SliverOverlapInjector.handle')),
        sliver: _child(props['sliver'], children),
      );
    case 'SliverPadding':
      return SliverPadding(
        padding: _insets(props['padding'])!,
        sliver: _child(props['sliver'], children),
      );
    case 'SliverPersistentHeader':
      return SliverPersistentHeader(
        delegate: (throw UnimplementedError('tb: unsupported SliverPersistentHeader.delegate')),
      );
    case 'SliverReorderableList':
      return SliverReorderableList(
        itemBuilder: (throw UnimplementedError('tb: unsupported SliverReorderableList.itemBuilder')),
        itemCount: _int(props['itemCount'])!,
        onReorder: (throw UnimplementedError('tb: unsupported SliverReorderableList.onReorder')),
        itemExtent: _double(props['itemExtent']),
        prototypeItem: _child(props['prototypeItem'], children),
        autoScrollerVelocityScalar: _double(props['autoScrollerVelocityScalar']),
      );
    case 'SliverResizingHeader':
      return SliverResizingHeader(
        minExtentPrototype: _child(props['minExtentPrototype'], children),
        maxExtentPrototype: _child(props['maxExtentPrototype'], children),
        child: _child(props['child'], children),
      );
    case 'SliverSafeArea':
      return SliverSafeArea(
        sliver: _child(props['sliver'], children)!,
      );
    case 'SliverVisibility':
      return SliverVisibility(
        sliver: _child(props['sliver'], children)!,
      );
    case 'SnackBar':
      return SnackBar(
        content: _child(props['content'], children)!,
        backgroundColor: _color(props['backgroundColor'], theme),
        elevation: _double(props['elevation']),
        margin: _insets(props['margin']),
        padding: _insets(props['padding']),
        width: _double(props['width']),
        actionOverflowThreshold: _double(props['actionOverflowThreshold']),
        showCloseIcon: _bool(props['showCloseIcon']),
        closeIconColor: _color(props['closeIconColor'], theme),
        persist: _bool(props['persist']),
      );
    case 'SnackBarAction':
      return SnackBarAction(
        textColor: _color(props['textColor'], theme),
        disabledTextColor: _color(props['disabledTextColor'], theme),
        backgroundColor: _color(props['backgroundColor'], theme),
        disabledBackgroundColor: _color(props['disabledBackgroundColor'], theme),
        label: (_str(props['label']) ?? '')!,
        onPressed: () {},
      );
    case 'SpellCheckSuggestionsToolbar':
      return SpellCheckSuggestionsToolbar(
        anchor: (throw UnimplementedError('tb: unsupported SpellCheckSuggestionsToolbar.anchor')),
        buttonItems: (throw UnimplementedError('tb: unsupported SpellCheckSuggestionsToolbar.buttonItems')),
      );
    case 'Stack':
      return Stack(
        textDirection: _enum(TextDirection.values, props['textDirection']),
      );
    case 'StatefulBuilder':
      return StatefulBuilder(
        builder: (throw UnimplementedError('tb: unsupported StatefulBuilder.builder')),
      );
    case 'Stepper':
      return Stepper(
        steps: (throw UnimplementedError('tb: unsupported Stepper.steps')),
        elevation: _double(props['elevation']),
        margin: _insets(props['margin']),
        connectorThickness: _double(props['connectorThickness']),
        stepIconHeight: _double(props['stepIconHeight']),
        stepIconWidth: _double(props['stepIconWidth']),
        stepIconMargin: _insets(props['stepIconMargin']),
      );
    case 'StretchEffect':
      return StretchEffect(
        axis: _enum(Axis.values, props['axis'])!,
        child: _child(props['child'], children)!,
      );
    case 'StretchingOverscrollIndicator':
      return StretchingOverscrollIndicator(
        axisDirection: (throw UnimplementedError('tb: unsupported StretchingOverscrollIndicator.axisDirection')),
        child: _child(props['child'], children),
      );
    case 'SubmenuButton':
      return SubmenuButton(
        leadingIcon: _child(props['leadingIcon'], children),
        trailingIcon: _child(props['trailingIcon'], children),
        menuChildren: _children(props['menuChildren'], children)!,
        child: _child(props['child'], children),
      );
    case 'Switch':
      return Switch(
        value: _bool(props['value'])!,
        onChanged: (_) {},
        activeColor: _color(props['activeColor'], theme),
        activeThumbColor: _color(props['activeThumbColor'], theme),
        activeTrackColor: _color(props['activeTrackColor'], theme),
        inactiveThumbColor: _color(props['inactiveThumbColor'], theme),
        inactiveTrackColor: _color(props['inactiveTrackColor'], theme),
        focusColor: _color(props['focusColor'], theme),
        hoverColor: _color(props['hoverColor'], theme),
        splashRadius: _double(props['splashRadius']),
        padding: _insets(props['padding']),
      );
    case 'SwitchListTile':
      return SwitchListTile(
        value: _bool(props['value'])!,
        onChanged: (_) {},
        activeColor: _color(props['activeColor'], theme),
        activeThumbColor: _color(props['activeThumbColor'], theme),
        activeTrackColor: _color(props['activeTrackColor'], theme),
        inactiveThumbColor: _color(props['inactiveThumbColor'], theme),
        inactiveTrackColor: _color(props['inactiveTrackColor'], theme),
        splashRadius: _double(props['splashRadius']),
        tileColor: _color(props['tileColor'], theme),
        title: _child(props['title'], children),
        subtitle: _child(props['subtitle'], children),
        isThreeLine: _bool(props['isThreeLine']),
        dense: _bool(props['dense']),
        contentPadding: _insets(props['contentPadding']),
        secondary: _child(props['secondary'], children),
        selectedTileColor: _color(props['selectedTileColor'], theme),
        enableFeedback: _bool(props['enableFeedback']),
        hoverColor: _color(props['hoverColor'], theme),
      );
    case 'Tab':
      return Tab(
        text: (_str(props['text']) ?? ''),
        icon: _child(props['icon'], children),
        iconMargin: _insets(props['iconMargin']),
        height: _double(props['height']),
        child: _child(props['child'], children),
      );
    case 'TabBar':
      return TabBar(
        tabs: _children(props['tabs'], children)!,
        padding: _insets(props['padding']),
        indicatorColor: _color(props['indicatorColor'], theme),
        dividerColor: _color(props['dividerColor'], theme),
        dividerHeight: _double(props['dividerHeight']),
        labelColor: _color(props['labelColor'], theme),
        labelStyle: _textStyle(props['labelStyle'], theme),
        labelPadding: _insets(props['labelPadding']),
        unselectedLabelColor: _color(props['unselectedLabelColor'], theme),
        unselectedLabelStyle: _textStyle(props['unselectedLabelStyle'], theme),
        enableFeedback: _bool(props['enableFeedback']),
        splashBorderRadius: _radius(props['splashBorderRadius']),
      );
    case 'TabBarView':
      return TabBarView(
        children: _children(props['children'], children)!,
      );
    case 'TabPageSelector':
      return TabPageSelector(
        color: _color(props['color'], theme),
        selectedColor: _color(props['selectedColor'], theme),
      );
    case 'TabPageSelectorIndicator':
      return TabPageSelectorIndicator(
        backgroundColor: _color(props['backgroundColor'], theme)!,
        borderColor: _color(props['borderColor'], theme)!,
        size: _double(props['size'])!,
      );
    case 'Table':
      return Table(
        textDirection: _enum(TextDirection.values, props['textDirection']),
      );
    case 'TableCell':
      return TableCell(
        child: _child(props['child'], children)!,
      );
    case 'Text':
      return Text(
        (_str(props['data']) ?? ''),
        style: _textStyle(props['style'], theme),
        textAlign: _enum(TextAlign.values, props['textAlign']),
        textDirection: _enum(TextDirection.values, props['textDirection']),
        softWrap: _bool(props['softWrap']),
        overflow: _enum(TextOverflow.values, props['overflow']),
        textScaleFactor: _double(props['textScaleFactor']),
        maxLines: _int(props['maxLines']),
        semanticsLabel: (_str(props['semanticsLabel']) ?? ''),
        semanticsIdentifier: (_str(props['semanticsIdentifier']) ?? ''),
        selectionColor: _color(props['selectionColor'], theme),
      );
    case 'TextField':
      return TextField(
        style: _textStyle(props['style'], theme),
        textDirection: _enum(TextDirection.values, props['textDirection']),
        showCursor: _bool(props['showCursor']),
        autocorrect: _bool(props['autocorrect']),
        maxLines: _int(props['maxLines']),
        minLines: _int(props['minLines']),
        maxLength: _int(props['maxLength']),
        enabled: _bool(props['enabled']),
        ignorePointers: _bool(props['ignorePointers']),
        cursorHeight: _double(props['cursorHeight']),
        cursorOpacityAnimates: _bool(props['cursorOpacityAnimates']),
        cursorColor: _color(props['cursorColor'], theme),
        cursorErrorColor: _color(props['cursorErrorColor'], theme),
        enableInteractiveSelection: _bool(props['enableInteractiveSelection']),
        selectAllOnFocus: _bool(props['selectAllOnFocus']),
        restorationId: (_str(props['restorationId']) ?? ''),
      );
    case 'TextMagnifier':
      return TextMagnifier(
        magnifierInfo: (throw UnimplementedError('tb: unsupported TextMagnifier.magnifierInfo')),
      );
    case 'TextSelectionGestureDetector':
      return TextSelectionGestureDetector(
        child: _child(props['child'], children)!,
      );
    case 'TextSelectionToolbar':
      return TextSelectionToolbar(
        anchorAbove: (throw UnimplementedError('tb: unsupported TextSelectionToolbar.anchorAbove')),
        anchorBelow: (throw UnimplementedError('tb: unsupported TextSelectionToolbar.anchorBelow')),
        children: _children(props['children'], children)!,
      );
    case 'TextSelectionToolbarTextButton':
      return TextSelectionToolbarTextButton(
        child: _child(props['child'], children)!,
        padding: _insets(props['padding'])!,
        alignment: _alignment(props['alignment']),
      );
    case 'Texture':
      return Texture(
        textureId: _int(props['textureId'])!,
      );
    case 'Theme':
      return Theme(
        data: (throw UnimplementedError('tb: unsupported Theme.data')),
        child: _child(props['child'], children)!,
      );
    case 'TickerMode':
      return TickerMode(
        enabled: _bool(props['enabled'])!,
        child: _child(props['child'], children)!,
      );
    case 'TimePickerDialog':
      return TimePickerDialog(
        initialTime: (throw UnimplementedError('tb: unsupported TimePickerDialog.initialTime')),
        cancelText: (_str(props['cancelText']) ?? ''),
        confirmText: (_str(props['confirmText']) ?? ''),
        helpText: (_str(props['helpText']) ?? ''),
        errorInvalidText: (_str(props['errorInvalidText']) ?? ''),
        hourLabelText: (_str(props['hourLabelText']) ?? ''),
        minuteLabelText: (_str(props['minuteLabelText']) ?? ''),
        restorationId: (_str(props['restorationId']) ?? ''),
      );
    case 'Title':
      return Title(
        color: _color(props['color'], theme)!,
        child: _child(props['child'], children)!,
      );
    case 'ToggleButtons':
      return ToggleButtons(
        children: _children(props['children'], children)!,
        isSelected: (throw UnimplementedError('tb: unsupported ToggleButtons.isSelected')),
        textStyle: _textStyle(props['textStyle'], theme),
        constraints: _constraints(props['constraints']),
        color: _color(props['color'], theme),
        selectedColor: _color(props['selectedColor'], theme),
        disabledColor: _color(props['disabledColor'], theme),
        fillColor: _color(props['fillColor'], theme),
        focusColor: _color(props['focusColor'], theme),
        highlightColor: _color(props['highlightColor'], theme),
        hoverColor: _color(props['hoverColor'], theme),
        splashColor: _color(props['splashColor'], theme),
        borderColor: _color(props['borderColor'], theme),
        selectedBorderColor: _color(props['selectedBorderColor'], theme),
        disabledBorderColor: _color(props['disabledBorderColor'], theme),
        borderRadius: _radius(props['borderRadius']),
        borderWidth: _double(props['borderWidth']),
      );
    case 'Tooltip':
      return Tooltip(
        message: (_str(props['message']) ?? ''),
        height: _double(props['height']),
        constraints: _constraints(props['constraints']),
        padding: _insets(props['padding']),
        margin: _insets(props['margin']),
        verticalOffset: _double(props['verticalOffset']),
        preferBelow: _bool(props['preferBelow']),
        excludeFromSemantics: _bool(props['excludeFromSemantics']),
        textStyle: _textStyle(props['textStyle'], theme),
        textAlign: _enum(TextAlign.values, props['textAlign']),
        waitDuration: _duration(props['waitDuration']),
        showDuration: _duration(props['showDuration']),
        exitDuration: _duration(props['exitDuration']),
        enableFeedback: _bool(props['enableFeedback']),
        ignorePointer: _bool(props['ignorePointer']),
        child: _child(props['child'], children),
      );
    case 'TooltipVisibility':
      return TooltipVisibility(
        visible: _bool(props['visible'])!,
        child: _child(props['child'], children)!,
      );
    case 'Transform':
      return Transform(
        transform: (throw UnimplementedError('tb: unsupported Transform.transform')),
        alignment: _alignment(props['alignment']),
      );
    case 'TreeSliver':
      return TreeSliver(
        tree: (throw UnimplementedError('tb: unsupported TreeSliver.tree')),
      );
    case 'TwoDimensionalScrollable':
      return TwoDimensionalScrollable(
        horizontalDetails: (throw UnimplementedError('tb: unsupported TwoDimensionalScrollable.horizontalDetails')),
        verticalDetails: (throw UnimplementedError('tb: unsupported TwoDimensionalScrollable.verticalDetails')),
        viewportBuilder: (throw UnimplementedError('tb: unsupported TwoDimensionalScrollable.viewportBuilder')),
        restorationId: (_str(props['restorationId']) ?? ''),
      );
    case 'UnconstrainedBox':
      return UnconstrainedBox(
        child: _child(props['child'], children),
        textDirection: _enum(TextDirection.values, props['textDirection']),
        constrainedAxis: _enum(Axis.values, props['constrainedAxis']),
      );
    case 'UndoHistory':
      return UndoHistory(
        value: (throw UnimplementedError('tb: unsupported UndoHistory.value')),
        onTriggered: (throw UnimplementedError('tb: unsupported UndoHistory.onTriggered')),
        focusNode: (throw UnimplementedError('tb: unsupported UndoHistory.focusNode')),
        child: _child(props['child'], children)!,
      );
    case 'UserAccountsDrawerHeader':
      return UserAccountsDrawerHeader(
        margin: _insets(props['margin']),
        currentAccountPicture: _child(props['currentAccountPicture'], children),
        otherAccountsPictures: _children(props['otherAccountsPictures'], children),
        accountName: _child(props['accountName'], children),
        accountEmail: _child(props['accountEmail'], children),
      );
    case 'ValueListenableBuilder':
      return ValueListenableBuilder(
        valueListenable: (throw UnimplementedError('tb: unsupported ValueListenableBuilder.valueListenable')),
        builder: (throw UnimplementedError('tb: unsupported ValueListenableBuilder.builder')),
        child: _child(props['child'], children),
      );
    case 'VerticalDivider':
      return VerticalDivider(
        width: _double(props['width']),
        thickness: _double(props['thickness']),
        indent: _double(props['indent']),
        endIndent: _double(props['endIndent']),
        color: _color(props['color'], theme),
      );
    case 'View':
      return View(
        view: (throw UnimplementedError('tb: unsupported View.view')),
        child: _child(props['child'], children)!,
      );
    case 'ViewAnchor':
      return ViewAnchor(
        view: _child(props['view'], children),
        child: _child(props['child'], children)!,
      );
    case 'Viewport':
      return Viewport(
        offset: (throw UnimplementedError('tb: unsupported Viewport.offset')),
        cacheExtent: _double(props['cacheExtent']),
      );
    case 'Visibility':
      return Visibility(
        child: _child(props['child'], children)!,
      );
    case 'WidgetInspector':
      return WidgetInspector(
        child: _child(props['child'], children)!,
        tapBehaviorButtonBuilder: (throw UnimplementedError('tb: unsupported WidgetInspector.tapBehaviorButtonBuilder')),
        exitWidgetSelectionButtonBuilder: (throw UnimplementedError('tb: unsupported WidgetInspector.exitWidgetSelectionButtonBuilder')),
        moveExitWidgetSelectionButtonBuilder: (throw UnimplementedError('tb: unsupported WidgetInspector.moveExitWidgetSelectionButtonBuilder')),
      );
    case 'WidgetToRenderBoxAdapter':
      return WidgetToRenderBoxAdapter(
        renderBox: (throw UnimplementedError('tb: unsupported WidgetToRenderBoxAdapter.renderBox')),
      );
    case 'WillPopScope':
      return WillPopScope(
        child: _child(props['child'], children)!,
        onWillPop: (throw UnimplementedError('tb: unsupported WillPopScope.onWillPop')),
      );
    case 'Wrap':
      return Wrap(
        textDirection: _enum(TextDirection.values, props['textDirection']),
      );
    case 'YearPicker':
      return YearPicker(
        firstDate: (throw UnimplementedError('tb: unsupported YearPicker.firstDate')),
        lastDate: (throw UnimplementedError('tb: unsupported YearPicker.lastDate')),
        selectedDate: (throw UnimplementedError('tb: unsupported YearPicker.selectedDate')),
        onChanged: (_) {},
      );
  }
  return null;
}

Key? _key(Object? value) => value == null ? null : ValueKey<String>(value.toString());

String? _str(Object? value) => value?.toString();

int? _int(Object? value) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '');
}

double? _double(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '');
}

num? _num(Object? value) => value is num ? value : num.tryParse(value?.toString() ?? '');

bool? _bool(Object? value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) return value == 'true' || value == '1';
  return null;
}

Color? _color(Object? value, ThemeData theme) {
  if (value is num) return Color(value.toInt());
  if (value is! String) return null;
  final scheme = theme.colorScheme;
  final semantic = switch (value) {
    'primary' => scheme.primary,
    'onPrimary' => scheme.onPrimary,
    'primaryContainer' => scheme.primaryContainer,
    'secondary' => scheme.secondary,
    'surface' => scheme.surface,
    'onSurface' => scheme.onSurface,
    'onSurfaceVariant' => scheme.onSurfaceVariant,
    'outline' => scheme.outline,
    'error' => scheme.error,
    _ => null,
  };
  if (semantic != null) return semantic;
  var text = value.startsWith('#') ? value.substring(1) : value;
  if (text.length == 6) text = 'FF$text';
  final parsed = int.tryParse(text, radix: 16);
  return parsed == null ? null : Color(parsed);
}

EdgeInsets? _insets(Object? value) {
  if (value is num) return EdgeInsets.all(value.toDouble());
  if (value is List) {
    final values = value.whereType<num>().map((e) => e.toDouble()).toList();
    if (values.length == 1) return EdgeInsets.all(values[0]);
    if (values.length == 2) {
      return EdgeInsets.symmetric(horizontal: values[0], vertical: values[1]);
    }
    if (values.length == 4) {
      return EdgeInsets.fromLTRB(values[0], values[1], values[2], values[3]);
    }
  }
  return null;
}

Alignment? _alignment(Object? value) {
  final text = value?.toString();
  return switch (text) {
    'topLeft' => Alignment.topLeft,
    'topCenter' => Alignment.topCenter,
    'topRight' => Alignment.topRight,
    'centerLeft' => Alignment.centerLeft,
    'center' => Alignment.center,
    'centerRight' => Alignment.centerRight,
    'bottomLeft' => Alignment.bottomLeft,
    'bottomCenter' => Alignment.bottomCenter,
    'bottomRight' => Alignment.bottomRight,
    _ => null,
  };
}

BorderRadius? _radius(Object? value) {
  if (value is num) return BorderRadius.circular(value.toDouble());
  return null;
}

BoxConstraints? _constraints(Object? value) {
  if (value is! Map) return null;
  return BoxConstraints(
    minWidth: _double(value['minWidth']) ?? 0,
    minHeight: _double(value['minHeight']) ?? 0,
    maxWidth: _double(value['maxWidth']) ?? double.infinity,
    maxHeight: _double(value['maxHeight']) ?? double.infinity,
  );
}

Duration? _duration(Object? value) {
  final ms = _int(value);
  return ms == null ? null : Duration(milliseconds: ms);
}

Curve? _curve(Object? value) {
  return switch (value?.toString()) {
    'easeIn' => Curves.easeIn,
    'easeOut' => Curves.easeOut,
    'easeInOut' => Curves.easeInOut,
    'bounceOut' => Curves.bounceOut,
    _ => null,
  };
}

FontWeight? _fontWeight(Object? value) {
  return switch (value?.toString()) {
    'w300' => FontWeight.w300,
    'w400' || 'normal' => FontWeight.w400,
    'w500' => FontWeight.w500,
    'w600' => FontWeight.w600,
    'w700' || 'bold' => FontWeight.w700,
    'w800' => FontWeight.w800,
    _ => null,
  };
}

T? _enum<T extends Enum>(List<T> values, Object? value) {
  if (value == null) return null;
  final name = value.toString();
  for (final item in values) {
    if (item.name == name) return item;
  }
  return null;
}

IconData _iconData(Object? value) {
  return switch (value?.toString()) {
    'add' => Icons.add,
    'arrow_back' => Icons.arrow_back,
    'check' => Icons.check,
    'close' => Icons.close,
    'delete' => Icons.delete_outline,
    'edit' => Icons.edit_outlined,
    'home' => Icons.home_outlined,
    'info' => Icons.info_outline,
    'menu' => Icons.menu,
    'more' => Icons.more_horiz,
    'person' => Icons.person_outline,
    'search' => Icons.search,
    'settings' => Icons.settings_outlined,
    'share' => Icons.share_outlined,
    'star' => Icons.star_outline,
    _ => Icons.extension_outlined,
  };
}

Widget? _child(Object? value, List<Widget> children) {
  if (children.isNotEmpty) return children.first;
  return null;
}

List<Widget>? _children(Object? value, List<Widget> children) => children;

TextStyle? _textStyle(Object? value, ThemeData theme) {
  if (value is! Map) return null;
  return TextStyle(
    fontSize: _double(value['fontSize']),
    color: _color(value['color'], theme),
    fontWeight: _fontWeight(value['fontWeight']),
    height: _double(value['height']),
    letterSpacing: _double(value['letterSpacing']),
  );
}

