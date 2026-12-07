// vtest vflags: -ownership
module aionboarding
import sync.arc

struct MockClient {state ClientStatus}
fn (client &MockClient) status() ClientStatus {return client.state}
struct MockHost {mut: events []string urls []UrlKind clients []arc.Arc[Client] connect bool}
fn (mut host MockHost) telemetry(event string,key string,value string) {host.events<<'${event}|${key}|${value}'}
fn (mut host MockHost) open_url(kind UrlKind) ! {host.urls<<kind}
fn (mut host MockHost) spawn_sign_in(client arc.Arc[Client],connect bool) ! {host.clients<<client;host.connect=connect}
struct CountCallback {counter arc.Atomic[int]}
fn (callback &CountCallback) call(mut _ Host) ! {callback.counter.add(1)}
fn make_onboarding(status SignInStatus,plan ?Plan,young bool) ZedAiOnboarding {
 return ZedAiOnboarding{sign_in_status:status,plan:plan,account_too_young:young,continue_with_zed_ai:arc.new(Callback(NoopCallback{})),sign_in:arc.new(Callback(NoopCallback{}))}
}
fn test_sign_in_status_conversion_priority() {
 assert sign_in_status(ClientStatus{signing_in:true,signed_out:true})==.signing_in
 assert sign_in_status(ClientStatus{signed_out:true})==.signed_out
 assert sign_in_status(ClientStatus{})==.signed_in
}
fn test_all_signed_in_plan_routes_and_stamps() {
 plans_list:=[Plan.zed_pro_trial,.zed_pro,.zed_business,.zed_vip,.zed_student]
 titles:=['Welcome to the Zed Pro Trial','Welcome to Zed Pro','Welcome to Zed Business','Welcome to Zed VIP','Welcome to Zed Student']
 stamps:=['ProTrialStamp','ProUserStamp','BusinessStamp','VipStamp','StudentStamp']
 for i in 0..plans_list.len {
  tree:=make_onboarding(.signed_in,plans_list[i],false).render()
  assert tree.children[0].children[0].id==stamps[i]
  assert tree.children[1].text==titles[i]
  assert 'alpha:0.8' in tree.children[0].children[0].styles
 }
}
fn test_free_and_young_account_branches_and_urls() {
 counter:=arc.new_atomic(0)
 regular:=make_onboarding(.signed_in,none,false).with_dismiss(CountCallback{counter:counter.clone()}).render()
 assert regular.children.len==4
 assert regular.children[1].children[1].id=='free_plan'
 assert regular.children[3].children[1].id=='pro_trial:true'
 mut host:=MockHost{}
 assert regular.children[3].children[2].click(mut host) or {panic(err)}
 assert host.urls==[UrlKind.start_trial]
 assert regular.children[2].children[0].click(mut host) or {panic(err)}
 assert counter.load()==1
 assert host.events[1]=='Banner Dismissed|source|AI Onboarding'
 young:=make_onboarding(.signed_in,Plan.zed_free,true).with_dismiss(NoopCallback{}).render()
 assert young.children.len==3
 assert young.children[1].kind=='young_account_banner'
 assert young.children[2].children[2].click(mut host) or {panic(err)}
 assert host.urls==[UrlKind.start_trial,.upgrade_to_pro]
}
fn test_sign_in_button_disabled_and_retained_client_job() {
 signing:=make_onboarding(.signing_in,none,false).render()
 mut host:=MockHost{}
 assert !(signing.children[3].click(mut host) or {panic(err)})
 assert host.events.len==0
 mut client:=arc.new(Client(MockClient{state:ClientStatus{signed_out:true}}))
 weak:=client.downgrade()
 user:=UserSnapshot{}
 tree:=new_onboarding(client.clone(),&user,arc.new(Callback(NoopCallback{}))).render()
 client.drop()
 assert tree.children[3].click(mut host) or {panic(err)}
 assert host.connect && host.clients.len==1
 assert host.clients[0].strong_count()>=2
 assert host.events==['Start Trial Clicked|state|pre-sign-in']
 if mut retained:=weak.upgrade() {retained.drop()}else{assert false}
}
fn test_preview_covers_all_eight_states() {tree:=preview();assert tree.children.len==8;assert tree.children[0].text=='Not Signed-in';assert tree.children[7].text=='Student Plan'}
