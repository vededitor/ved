// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/ai_onboarding/src/ai_onboarding.rs.
module aionboarding
import sync.arc

pub fn (onboarding &ZedAiOnboarding) render_dismiss_button() ?Element {
 if callback:=onboarding.dismiss_onboarding {
  return Element{kind:'h_flex',styles:['absolute','top_0','right_0'],children:[Element{kind:'icon_button',id:'dismiss_onboarding',text:'Close',styles:['icon_size:small','tooltip:Dismiss'],action:Action{kind:.dismiss,callback:callback.clone()}}]}
 }
 return none
}
pub fn (onboarding &ZedAiOnboarding) render_sign_in_disclaimer() Element {
 mut children:=[]Element{}
 mut styles:=['w_full','relative','gap_1']
 children<<headline('Welcome to Zed AI')
 children<<label('Sign in to try GPT Luna. Your 14 days begin when you start the trial.',['color:muted','mb_2'])
 children<<plans('sign_in_upsell')
 mut sign_in:=button('sign_in','Sign In to Try GPT Luna',Action{kind:.sign_in,callback:onboarding.sign_in.clone()})
 sign_in.disabled=onboarding.sign_in_status==.signing_in
 children<<sign_in
 append_dismiss(mut children,onboarding)
 return Element{kind:'v_flex',styles:styles,children:children}
}
pub fn (onboarding &ZedAiOnboarding) render_free_plan_state() Element {
 mut children:=[]Element{}
 mut styles:=['w_full','relative','gap_1']
 children<<headline('Welcome to Zed AI')
 if onboarding.account_too_young {
  styles=['relative','min_w_0','gap_1']
  children<<Element{kind:'young_account_banner'}
  children<<Element{kind:'v_flex',styles:['mt_2','gap_1'],children:[
   Element{kind:'h_flex',styles:['gap_2'],children:[label('Pro',['size:small','color:accent','buffer_font']),divider()]},
   plans('pro_plan'),button('pro','Get Started',Action{kind:.upgrade})
  ]}
 }else{
  children<<Element{kind:'v_flex',styles:['mt_2','gap_1'],children:[
   Element{kind:'h_flex',styles:['gap_2'],children:[label('Free',['size:small','color:muted','buffer_font']),label('(Current Plan)',['size:small','color:text_muted','opacity:0.6','buffer_font']),divider()]},plans('free_plan')
  ]}
  append_dismiss(mut children,onboarding)
  children<<Element{kind:'v_flex',styles:['mt_2','gap_1'],children:[
   Element{kind:'h_flex',styles:['gap_2'],children:[label('Pro Trial',['size:small','color:accent','buffer_font']),divider()]},
   plans('pro_trial:true'),button('pro','Start Free Trial',Action{kind:.start_trial})
  ]}
 }
 return Element{kind:'v_flex',styles:styles,children:children}
}
fn (onboarding &ZedAiOnboarding) plan_state(stamp_element Element,title string,subtitle string,definition string) Element {
 mut children:=[]Element{}
 mut styles:=['w_full','relative','gap_1']
 children<<stamp_element
 children<<headline(title)
 children<<label(subtitle,['color:muted','mb_2'])
 children<<plans(definition)
 append_dismiss(mut children,onboarding)
 return Element{kind:'v_flex',styles:styles,children:children}
}
pub fn (onboarding &ZedAiOnboarding) render_trial_state() Element {
 return onboarding.plan_state(pro_trial_stamp(),'Welcome to the Zed Pro Trial','Included for 14 days from when your trial started:','pro_trial:false')
}
pub fn (onboarding &ZedAiOnboarding) render_pro_plan_state() Element {return onboarding.plan_state(certified_user_stamp(),'Welcome to Zed Pro',"Here's what you get:",'pro_plan')}
pub fn (onboarding &ZedAiOnboarding) render_business_plan_state() Element {return onboarding.plan_state(business_stamp(),'Welcome to Zed Business',"Here's what you get:",'business_plan')}
pub fn (onboarding &ZedAiOnboarding) render_vip_plan_state() Element {return onboarding.plan_state(vip_stamp(),'Welcome to Zed VIP',"Here's what you get:",'vip_plan')}
pub fn (onboarding &ZedAiOnboarding) render_student_plan_state() Element {return onboarding.plan_state(student_stamp(),'Welcome to Zed Student',"Here's what you get:",'student_plan')}
pub fn (onboarding ZedAiOnboarding) render() Element {
 if onboarding.sign_in_status!=.signed_in {return onboarding.render_sign_in_disclaimer()}
 plan:=onboarding.plan or {Plan.zed_free}
 return match plan {
  .zed_free {onboarding.render_free_plan_state()}
  .zed_pro_trial {onboarding.render_trial_state()}
  .zed_pro {onboarding.render_pro_plan_state()}
  .zed_business {onboarding.render_business_plan_state()}
  .zed_vip {onboarding.render_vip_plan_state()}
  .zed_student {onboarding.render_student_plan_state()}
 }
}
pub fn scope() string {return 'Onboarding'}
pub fn name() string {return 'Agent New User Onboarding'}
pub fn description() string {return 'The onboarding surface shown to new agent panel users, guiding them through signing in to Zed and selecting a plan before they can start using the agent.'}
pub fn preview_onboarding(status SignInStatus,plan ?Plan,young bool) Element {
 return Element{kind:'div',styles:['w_full','min_w_40','max_w_px:1100'],children:[Element{kind:'agent_panel_onboarding_card',children:[ZedAiOnboarding{sign_in_status:status,plan:plan,account_too_young:young,continue_with_zed_ai:arc.new(Callback(NoopCallback{})),sign_in:arc.new(Callback(NoopCallback{}))}.render()]}]}
}
fn example(title string,child Element) Element {return Element{kind:'single_example',text:title,children:[child]}}
pub fn preview() Element {
 return Element{kind:'v_flex',styles:['min_w_0','gap_4'],children:[
  example('Not Signed-in',preview_onboarding(.signed_out,none,false)),
  example('Young Account',preview_onboarding(.signed_in,none,true)),
  example('Free Plan',preview_onboarding(.signed_in,Plan.zed_free,false)),
  example('Pro Trial',preview_onboarding(.signed_in,Plan.zed_pro_trial,false)),
  example('Pro Plan',preview_onboarding(.signed_in,Plan.zed_pro,false)),
  example('Business Plan',preview_onboarding(.signed_in,Plan.zed_business,false)),
  example('VIP Plan',preview_onboarding(.signed_in,Plan.zed_vip,false)),
  example('Student Plan',preview_onboarding(.signed_in,Plan.zed_student,false))
 ]}
}

fn append_dismiss(mut children []Element,onboarding &ZedAiOnboarding) {
 if dismiss:=onboarding.render_dismiss_button() {children<<dismiss}
}
