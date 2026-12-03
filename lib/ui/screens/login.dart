import 'package:app/constants/constants.dart';
import 'package:app/exceptions/exceptions.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/mixins/stream_subscriber.dart';
import 'package:app/providers/providers.dart';
import 'package:app/ui/screens/screens.dart';
import 'package:app/ui/widgets/qr_login_button.dart';
import 'package:app/ui/widgets/widgets.dart';
import 'package:app/utils/preferences.dart' as preferences;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'package:provider/provider.dart';

class LoginScreen extends StatefulWidget {
  static const routeName = '/login';
  static const expiredSessionArgument = 'anonymous_session_expired';

  const LoginScreen({Key? key}) : super(key: key);

  @override
  _LoginScreenState createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with StreamSubscriber {
  final formKey = GlobalKey<FormState>();
  var _authenticating = false;
  var _showPassword = false;
  var _logoTapCount = 0;
  var _expiredNoticeShown = false;
  late final AuthProvider _auth;

  late String _email;
  late String _password;
  late String _host;

  @override
  void initState() {
    super.initState();
    _auth = context.read();
    context.read<BrandingProvider>().load();
    context.read<WelcomeMessageProvider>().load();

    // Try looking for stored values in local storage
    setState(() {
      _host = preferences.host ?? '';
      _email = preferences.userEmail ?? '';
    });
  }

  @override
  void dispose() {
    unsubscribeAll();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_expiredNoticeShown) return;
    _expiredNoticeShown = true;

    final arguments = ModalRoute.of(context)?.settings.arguments;
    if (arguments != LoginScreen.expiredSessionArgument) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).anonymousSessionExpired),
        ),
      );
    });
  }

  Future<void> showErrorDialog(BuildContext context, {String? message}) async {
    final l10n = AppLocalizations.of(context);

    await showDialog(
      context: context,
      builder: (BuildContext context) => CupertinoAlertDialog(
        title: Text(l10n.commonError),
        content: Text(message ?? l10n.loginErrorGeneric),
        actions: <Widget>[
          CupertinoDialogAction(
            isDefaultAction: true,
            child: Text(l10n.commonOk),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }

  String standardizeHost(String host) {
    host = host.trim().replaceAll(RegExp(r'/+$'), '');

    if (!host.startsWith("http://") && !host.startsWith("https://")) {
      host = "https://" + host;
    }

    return host;
  }

  void redirectToDataLoadingScreen() {
    Navigator.of(
      context,
      rootNavigator: true,
    ).pushReplacementNamed(DataLoadingScreen.routeName);
  }

  void _onLogoTap() {
    _logoTapCount++;
    if (_logoTapCount < 5) return;

    _logoTapCount = 0;
    Navigator.of(context).pushNamed(LogScreen.routeName);
  }

  Widget _logo(BrandingProvider branding) {
    final fallback = Image.asset(
      'assets/images/logo.png',
      width: 160,
      height: 160,
      fit: BoxFit.contain,
    );
    final logoUrl = branding.logoUrl;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _onLogoTap,
      child: logoUrl == null
          ? fallback
          : CachedNetworkImage(
              imageUrl: logoUrl,
              width: 160,
              height: 160,
              fit: BoxFit.contain,
              placeholder: (_, __) => fallback,
              errorWidget: (_, __, ___) => fallback,
            ),
    );
  }

  Future<void> attemptLogin() async {
    final form = formKey.currentState!;
    var successful = false;

    if (!form.validate()) return;

    form.save();
    setState(() => _authenticating = true);

    try {
      _host = standardizeHost(_host);
      final challenge = await _auth.login(
        host: _host,
        email: _email,
        password: _password,
      );
      if (!mounted) return;

      if (challenge != null) {
        _gotoTwoFactorChallenge(challenge);
        return;
      }

      await _auth.tryGetAuthUser();
      successful = true;
    } on HttpResponseException catch (error) {
      if (!mounted) return;
      await showErrorDialog(
        context,
        message: error.response.statusCode == 401
            ? AppLocalizations.of(context).loginInvalidCredentials
            : null,
      );
    } catch (error) {
      if (!mounted) return;
      await showErrorDialog(context);
    } finally {
      if (mounted) setState(() => _authenticating = false);
    }

    if (successful && mounted) {
      preferences.host = _host;
      preferences.userEmail = _email;
      redirectToDataLoadingScreen();
    }
  }

  void _gotoTwoFactorChallenge(TwoFactorChallenge challenge) {
    Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (_) => TwoFactorChallengeScreen(
          host: _host,
          email: _email,
          loginToken: challenge.loginToken,
        ),
      ),
    );
  }

  Future<void> attemptLoginWithOtp({
    required String host,
    required String token,
  }) async {
    var successful = false;
    setState(() => _authenticating = true);

    try {
      host = standardizeHost(host);
      await _auth.loginWithOneTimeToken(host: host, token: token);
      await _auth.tryGetAuthUser();
      successful = true;
    } on HttpResponseException catch (error) {
      if (!mounted) return;
      await showErrorDialog(
        context,
        message: error.response.statusCode == 401
            ? AppLocalizations.of(context).loginInvalidToken
            : null,
      );
    } catch (error) {
      if (!mounted) return;
      await showErrorDialog(context);
    } finally {
      if (mounted) setState(() => _authenticating = false);
    }

    if (successful && mounted) {
      preferences.host = host;
      redirectToDataLoadingScreen();
    }
  }

  @override
  Widget build(BuildContext context) {
    final branding = context.watch<BrandingProvider>();
    final welcomeMessage = context.watch<WelcomeMessageProvider>().message;
    final l10n = AppLocalizations.of(context);

    String? requireValue(value) =>
        value == null || value.isEmpty ? l10n.loginFieldRequired : null;

    return Scaffold(
      body: Stack(
        children: [
          GradientDecoratedContainer(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimensions.hPadding,
                ),
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      ...[
                        _logo(branding),
                        Text(
                          branding.displayName,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        if (branding.description != null)
                          Text(
                            branding.description!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: AppColors.muted),
                          ),
                        if (welcomeMessage != null && !welcomeMessage.isEmpty)
                          WelcomeMessageView(message: welcomeMessage),
                        TextFormField(
                          key: const ValueKey('login-host'),
                          keyboardType: TextInputType.url,
                          autocorrect: false,
                          autofillHints: null,
                          onChanged: (value) => _host = value,
                          onSaved: (value) => _host = value ?? '',
                          decoration: InputDecoration(
                            labelText: l10n.loginHostLabel,
                            hintText: l10n.loginHostHint,
                          ),
                          controller: TextEditingController(text: _host),
                          validator: requireValue,
                        ),
                        TextFormField(
                          key: const ValueKey('login-email'),
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                          autofillHints: [AutofillHints.email],
                          onChanged: (value) => _email = value,
                          onSaved: (value) => _email = value ?? '',
                          decoration: InputDecoration(
                            labelText: l10n.loginEmailLabel,
                            hintText: l10n.loginEmailHint,
                          ),
                          controller: TextEditingController(text: _email),
                          validator: requireValue,
                        ),
                        TextFormField(
                          key: const ValueKey('login-password'),
                          obscureText: !_showPassword,
                          keyboardType: TextInputType.visiblePassword,
                          autofillHints: [AutofillHints.password],
                          onChanged: (value) => _password = value,
                          onSaved: (value) => _password = value ?? '',
                          decoration: InputDecoration(
                            labelText: l10n.loginPasswordLabel,
                            suffixIcon: IconButton(
                              icon: Icon(
                                _showPassword
                                    ? CupertinoIcons.eye_slash_fill
                                    : CupertinoIcons.eye_fill,
                              ),
                              onPressed: () {
                                setState(() => _showPassword = !_showPassword);
                              },
                            ),
                          ),
                          validator: requireValue,
                        ),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            key: const ValueKey('login-submit'),
                            child: _authenticating
                                ? const SpinKitThreeBounce(
                                    color: AppColors.onHighlight,
                                    size: 16,
                                  )
                                : Text(l10n.loginSubmit),
                            onPressed: _authenticating ? null : attemptLogin,
                          ),
                        ),
                        _authenticating
                            ? SizedBox()
                            : GoogleSignInButton(
                                host: _host,
                                onAuthenticated: redirectToDataLoadingScreen,
                              ),
                        _authenticating
                            ? SizedBox()
                            : QrLoginButton(
                                onResult:
                                    ({
                                      required String host,
                                      required String token,
                                    }) {
                                      attemptLoginWithOtp(
                                        host: host,
                                        token: token,
                                      );
                                    },
                              ),
                        if (!_authenticating)
                          AnonymousLoginButton(
                            onAuthenticated: redirectToDataLoadingScreen,
                          ),
                      ].expand(
                        (widget) => [widget, const SizedBox(height: 12)],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: EdgeInsets.only(top: 8, right: 8),
                child: LanguageButton(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
